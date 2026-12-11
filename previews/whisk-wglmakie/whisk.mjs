// whisk.mjs — load and run a Whisk-compiled Julia module in a browser, worker or node.
//
//   import { instantiate } from './whisk.mjs';
//   const julia = await instantiate(wasmBytes);     // boots the Julia runtime
//   julia.exports.my_ccallable(3n, 4n);              // Base.@ccallable functions
//
// or, to keep a page responsive during long computations, in a Web Worker:
//
//   import { JuliaWorker } from './whisk.mjs';
//   const julia = new JuliaWorker(wasmBytes);
//   await julia.call('my_ccallable', [3n, 4n]);
//
// The module is a WASI "reactor" compiled for wasm64 (memory64): pointers and Julia
// `Int`s cross the boundary as BigInt. The host services it needs are implemented
// below: the WASI calls (output, time, randomness, files in an in-memory file system),
// and a way to wait for events and to switch between Julia tasks.

// WASI error numbers (wasi_snapshot_preview1)
const ERRNO = {
  SUCCESS: 0, ACCES: 2, BADF: 8, EXIST: 20, INVAL: 28, ISDIR: 31, NOENT: 44, NOSYS: 52,
  NOTDIR: 54, NOTEMPTY: 55, NOTSUP: 58,
};
// WASI file types
const FILETYPE = { CHARACTER_DEVICE: 2, DIRECTORY: 3, REGULAR_FILE: 4 };

/** Thrown out of the module when Julia calls exit(). */
export class JuliaExit extends Error {
  constructor(code) {
    super(`Julia exited with code ${code}`);
    this.code = code;
  }
}

/** A failed file operation inside the module's file system: carries the WASI errno. */
class FileError extends Error {
  constructor(errno, path) {
    super(`file system error ${errno}${path === undefined ? '' : `: ${path}`}`);
    this.errno = errno;
  }
}

/**
 * The file system of a Julia module: a tree of directories and files in memory.
 *
 * A wasm module has no access to the host's files. What Julia sees as its file system
 * (through WASI's file calls) is this object, which the host fills before or while the
 * module runs: with the sources of the standard library so that `using` can find them,
 * with data files, or with nothing at all.
 *
 *   const files = new FileSystem();
 *   files.unpack(tarBytes, '/julia/share/julia');
 *   files.writeFile('/data/input.csv', text);
 *   const julia = await instantiate(wasm, { files });
 *   files.readFile('/data/output.csv');
 */
const ARCHIVE_TIME = 1000000000n;

export class FileSystem {
  constructor() {
    this.inodes = 0;
    this.clock = 0n;
    this.root = this.node({ entries: new Map() });
  }

  /**
   * The time of a change, in nanoseconds since 1970. No two changes have the same
   * time, so a program that compares the times of a file (Julia's FileWatching through
   * the module's libuv) sees every change.
   */
  stamp() {
    const now = BigInt(Date.now()) * 1000000n;
    this.clock = now > this.clock ? now : this.clock + 1n;
    return this.clock;
  }

  /**
   * A new node: `{ entries }` for a directory, `{ data, size }` for a file. `modified`
   * is the time of its content and can be set by the program; `changed` is the time
   * of the last change of any kind.
   */
  node(content) {
    const time = this.stamp();
    return { inode: ++this.inodes, modified: time, changed: time, ...content };
  }

  /** Record that the content of `node` changed. */
  touch(node) {
    node.modified = node.changed = this.stamp();
  }

  /**
   * The node at `path` below the directory `from`, or undefined if there is none.
   * `..` cannot leave the root.
   */
  lookup(path, from = this.root) {
    const trail = [from];
    for (const name of path.split('/')) {
      if (name === '' || name === '.') continue;
      if (name === '..') {
        if (trail.length > 1) trail.pop();
        continue;
      }
      const current = trail[trail.length - 1];
      if (!current.entries) throw new FileError(ERRNO.NOTDIR, path);
      const next = current.entries.get(name);
      if (next === undefined) return undefined;
      trail.push(next);
    }
    return trail[trail.length - 1];
  }

  /** The directory that holds (or would hold) `path`, and the name of its last component. */
  parent(path, from = this.root) {
    const names = path.split('/').filter((name) => name !== '' && name !== '.');
    const name = names.pop();
    if (name === undefined || name === '..') throw new FileError(ERRNO.INVAL, path);
    const directory = this.lookup(names.join('/'), from);
    if (directory === undefined) throw new FileError(ERRNO.NOENT, path);
    if (!directory.entries) throw new FileError(ERRNO.NOTDIR, path);
    return { directory, name };
  }

  /** Create the directory `path` and the directories above it that do not exist. */
  mkdir(path) {
    let current = this.root;
    for (const name of path.split('/')) {
      if (name === '' || name === '.') continue;
      if (!current.entries.has(name)) {
        current.entries.set(name, this.node({ entries: new Map() }));
        this.touch(current);
      }
      current = current.entries.get(name);
      if (!current.entries) throw new FileError(ERRNO.NOTDIR, path);
    }
    return current;
  }

  /**
   * Write a file (a string is stored as UTF-8), creating its directories. Returns the
   * file's node.
   */
  writeFile(path, content) {
    const data = typeof content === 'string' ? new TextEncoder().encode(content) : content;
    const names = path.split('/');
    const name = names.pop();
    const directory = this.mkdir(names.join('/'));
    const node = this.node({ data, size: data.length });
    directory.entries.set(name, node);
    this.touch(directory);
    return node;
  }

  /** The bytes of the file at `path`. */
  readFile(path) {
    const file = this.lookup(path);
    if (file === undefined) throw new FileError(ERRNO.NOENT, path);
    if (file.entries) throw new FileError(ERRNO.ISDIR, path);
    const bytes = file.data.subarray(0, file.size);
    return file.shared ? new Uint8Array(bytes) : bytes;
  }

  /** Whether something exists at `path`. */
  exists(path) {
    return this.lookup(path) !== undefined;
  }

  /**
   * Unpack a tar archive (uncompressed; ustar with pax or GNU long names) into the
   * directory `prefix`. Entries other than files and directories are skipped.
   * With `shareContents`, keep views of the archive and copy a file when Julia writes
   * to it. The caller must keep the archive bytes unchanged.
   *
   * The files get the modification time of one second after 1970, whatever the archive
   * says. Julia's cache files record the modification time of the sources they were
   * compiled from, which an archive made on another machine cannot reproduce; that
   * one time Julia accepts for any source file (it is what the Nix store gives its files).
   */
  unpack(archive, prefix = '/', { shareContents = false } = {}) {
    const text = new TextDecoder();
    const field = (offset, length) => {
      const bytes = archive.subarray(offset, offset + length);
      const end = bytes.indexOf(0);
      return text.decode(end < 0 ? bytes : bytes.subarray(0, end));
    };
    let longName;
    for (let offset = 0; offset + 512 <= archive.length;) {
      if (archive[offset] === 0) break;                   // the end-of-archive blocks
      const size = parseInt(field(offset + 124, 12), 8) || 0;
      const type = String.fromCharCode(archive[offset + 156] || 48);
      const content = archive.subarray(offset + 512, offset + 512 + size);
      const namePrefix = field(offset + 345, 155);
      const name = longName ?? (namePrefix ? `${namePrefix}/` : '') + field(offset, 100);
      longName = undefined;
      if (type === 'L') {
        longName = text.decode(content).replace(/\0+$/, '');
      } else if (type === 'x') {
        // pax records: "<length> <key>=<value>\n"
        const path = /(?:^|\n)\d+ path=([^\n]*)\n/.exec(text.decode(content));
        if (path) longName = path[1];
      } else if (type === '5') {
        this.mkdir(`${prefix}/${name}`);
      } else if (type === '0') {
        const file = this.writeFile(`${prefix}/${name}`, shareContents ? content : new Uint8Array(content));
        file.modified = ARCHIVE_TIME;
        if (shareContents) file.shared = true;
      }
      offset += 512 + Math.ceil(size / 512) * 512;
    }
  }

  /**
   * All files and directories as a tar archive, which `unpack` reads: the state of the
   * file system, to start another module with (see `instantiate`, `snapshot`). Times
   * are not kept; `unpack` gives every file the same one.
   */
  pack() {
    const encoder = new TextEncoder();
    const blocks = [];
    const header = (name, size, type) => {
      const block = new Uint8Array(512);
      const put = (text, offset, length) => block.set(encoder.encode(text).subarray(0, length), offset);
      put(name, 0, 100);
      put(type === '5' ? '0000755' : '0000644', 100, 8);
      put('0000000', 108, 8);
      put('0000000', 116, 8);
      put(size.toString(8).padStart(11, '0'), 124, 12);
      put('00000000001', 136, 12);
      block.fill(0x20, 148, 156);                         // the checksum counts as spaces
      put(type, 156, 1);
      put('ustar', 257, 6);
      put('00', 263, 2);
      put(block.reduce((sum, byte) => sum + byte, 0).toString(8).padStart(6, '0') + '\0 ', 148, 8);
      return block;
    };
    const padded = (bytes) => {
      const whole = new Uint8Array(Math.ceil(bytes.length / 512) * 512);
      whole.set(bytes);
      return whole;
    };
    const add = (path, node) => {
      const type = node.entries ? '5' : '0';
      const name = encoder.encode(node.entries ? `${path}/` : path);
      if (name.length > 100) {
        // a name too long for the header goes into an entry of its own before it
        const long = new Uint8Array(name.length + 1);
        long.set(name);
        blocks.push(header('././@LongLink', long.length, 'L'), padded(long));
      }
      const size = node.entries ? 0 : node.size;
      blocks.push(header(node.entries ? `${path}/` : path, size, type));
      if (node.entries) {
        for (const [entry, child] of node.entries) add(`${path}/${entry}`, child);
      } else {
        blocks.push(padded(node.data.subarray(0, node.size)));
      }
    };
    for (const [entry, child] of this.root.entries) add(entry, child);
    blocks.push(new Uint8Array(1024));                    // the end of an archive
    const archive = new Uint8Array(blocks.reduce((sum, block) => sum + block.length, 0));
    let offset = 0;
    for (const block of blocks) {
      archive.set(block, offset);
      offset += block.length;
    }
    return archive;
  }
}

/**
 * The WASI imports a Whisk module uses (the `_wasm64` variants: addresses and sizes
 * are 64-bit and arrive as BigInt).
 *
 * `output(fd, text)` receives what Julia writes to stdout (1) and stderr (2), `files`
 * is the module's file system, mounted as `/`, and `environment` its environment
 * variables. `open` is filled with the files the module has open, by descriptor.
 */
function wasiImports(getMemory, output, files, environment, open) {
  const view = () => new DataView(getMemory().buffer);
  const bytes = (pointer, length) => new Uint8Array(getMemory().buffer, Number(pointer), Number(length));
  const decoder = new TextDecoder();
  const encoder = new TextEncoder();
  const string = (pointer, length) => decoder.decode(bytes(pointer, length).slice());
  const variables = Object.entries(environment).map(([name, value]) => encoder.encode(`${name}=${value}\0`));

  // Open files. 0-2 are the standard streams; 3 is the root directory, which the libc
  // finds by asking for "preopened" directories and resolves every path against.
  const ROOT = 3;
  open.set(ROOT, { node: files.root, position: 0, append: false });
  let nextDescriptor = ROOT + 1;
  const descriptor = (fd) => {
    const entry = open.get(fd);
    if (entry === undefined) throw new FileError(ERRNO.BADF);
    return entry;
  };
  const directory = (fd) => {
    const { node } = descriptor(fd);
    if (!node.entries) throw new FileError(ERRNO.NOTDIR);
    return node;
  };
  const fileType = (node) => (node.entries ? FILETYPE.DIRECTORY : FILETYPE.REGULAR_FILE);

  // the scatter/gather lists of read and write calls: 16 bytes per (address, length)
  const buffers = (iovs, count) => {
    const v = view();
    return Array.from({ length: Number(count) }, (_, i) => {
      const entry = Number(iovs) + i * 16;
      return bytes(v.getBigUint64(entry, true), v.getBigUint64(entry + 8, true));
    });
  };
  const readAt = (node, position, targets) => {
    if (node.entries) throw new FileError(ERRNO.ISDIR);
    let read = 0;
    for (const target of targets) {
      const chunk = node.data.subarray(Math.min(position + read, node.size), Math.min(position + read + target.length, node.size));
      target.set(chunk);
      read += chunk.length;
      if (chunk.length < target.length) break;
    }
    return read;
  };
  const resize = (node, size) => {
    if (size > node.data.length) {
      // grow geometrically: files are mostly written in small appends
      const grown = new Uint8Array(Math.max(size, node.data.length * 2, 256));
      grown.set(node.data.subarray(0, node.size));
      node.data = grown;
      node.shared = false;
    } else if (size < node.size) {
      if (node.shared) {
        node.data = new Uint8Array(node.data.subarray(0, size));
        node.shared = false;
      } else {
        node.data.fill(0, size, node.size);
      }
    }
    node.size = size;
    files.touch(node);
  };
  const writeAt = (node, position, sources) => {
    if (node.entries) throw new FileError(ERRNO.ISDIR);
    const total = sources.reduce((sum, source) => sum + source.length, 0);
    if (position + total > node.size) resize(node, position + total);
    if (node.shared) {
      node.data = new Uint8Array(node.data);
      node.shared = false;
    }
    let written = 0;
    for (const source of sources) {
      node.data.set(source, position + written);
      written += source.length;
    }
    files.touch(node);
    return written;
  };
  const writeStatus = (pointer, node) => {
    const v = view();
    const at = Number(pointer);
    bytes(pointer, 64).fill(0);
    v.setBigUint64(at + 8, BigInt(node.inode), true);
    v.setUint8(at + 16, fileType(node));
    v.setBigUint64(at + 24, 1n, true);                                // links
    v.setBigUint64(at + 32, BigInt(node.entries ? 0 : node.size), true);
    v.setBigUint64(at + 40, node.modified, true);                     // accessed
    v.setBigUint64(at + 48, node.modified, true);
    v.setBigUint64(at + 56, node.changed, true);
  };
  const setSize = (pointer, value) => view().setBigUint64(Number(pointer), BigInt(value), true);
  // flags: 4 = set the modification time to `modified` (nanoseconds), 8 = to now
  const setTimes = (node, modified, flags) => {
    const now = files.stamp();
    if (flags & 4) node.modified = modified;
    else if (flags & 8) node.modified = now;
    node.changed = now;
  };

  const calls = {
    args_sizes_get(argc, argvBufSize) {
      setSize(argc, 0);
      setSize(argvBufSize, 0);
    },
    args_get() {},
    environ_sizes_get(count, bufSize) {
      setSize(count, variables.length);
      setSize(bufSize, variables.reduce((sum, variable) => sum + variable.length, 0));
    },
    environ_get(pointers, buffer) {
      let address = Number(buffer);
      variables.forEach((variable, i) => {
        bytes(address, variable.length).set(variable);
        setSize(Number(pointers) + 8 * i, address);
        address += variable.length;
      });
    },
    // clocks: realtime (0) is wall time, everything else is monotonic
    clock_time_get(clockId, _precision, result) {
      setSize(result, clockId === 0 ? BigInt(Date.now()) * 1000000n : BigInt(Math.round(performance.now() * 1e6)));
    },
    clock_res_get(_clockId, result) {
      setSize(result, 1000);
    },
    random_get(buffer, length) {
      const target = bytes(buffer, length);
      // getRandomValues fills at most 65536 bytes per call and rejects shared memory views
      for (let offset = 0; offset < target.length; offset += 65536) {
        const chunk = new Uint8Array(Math.min(65536, target.length - offset));
        crypto.getRandomValues(chunk);
        target.set(chunk, offset);
      }
    },
    sched_yield() {},
    proc_exit(code) {
      throw new JuliaExit(code);
    },

    // --- the root directory, announced to the libc ---
    fd_prestat_get(fd, result) {
      if (fd !== ROOT) throw new FileError(ERRNO.BADF);
      view().setUint8(Number(result), 0);                             // a directory
      setSize(Number(result) + 8, 1);                                 // the length of its name
    },
    fd_prestat_dir_name(fd, path) {
      if (fd !== ROOT) throw new FileError(ERRNO.BADF);
      view().setUint8(Number(path), 0x2f);                            // "/"
    },

    // --- open files ---
    fd_fdstat_get(fd, result) {
      const type = fd <= 2 ? FILETYPE.CHARACTER_DEVICE : fileType(descriptor(fd).node);
      bytes(result, 24).fill(0);
      view().setUint8(Number(result), type);
      view().setBigUint64(Number(result) + 8, 0xffffffffffffffffn, true);    // every right
      view().setBigUint64(Number(result) + 16, 0xffffffffffffffffn, true);
    },
    fd_fdstat_set_flags() {},
    fd_close(fd) {
      if (fd > ROOT && !open.delete(fd)) throw new FileError(ERRNO.BADF);
    },
    fd_read(fd, iovs, count, result) {
      if (fd === 0) return setSize(result, 0);                        // standard input is empty
      const entry = descriptor(fd);
      const read = readAt(entry.node, entry.position, buffers(iovs, count));
      entry.position += read;
      setSize(result, read);
    },
    fd_pread(fd, iovs, count, offset, result) {
      setSize(result, readAt(descriptor(fd).node, Number(offset), buffers(iovs, count)));
    },
    fd_write(fd, iovs, count, result) {
      const sources = buffers(iovs, count);
      if (fd === 1 || fd === 2) {
        output(fd, sources.map((source) => decoder.decode(source.slice(), { stream: true })).join(''));
        return setSize(result, sources.reduce((sum, source) => sum + source.length, 0));
      }
      const entry = descriptor(fd);
      if (entry.append) entry.position = entry.node.size;
      const written = writeAt(entry.node, entry.position, sources);
      entry.position += written;
      setSize(result, written);
    },
    fd_pwrite(fd, iovs, count, offset, result) {
      setSize(result, writeAt(descriptor(fd).node, Number(offset), buffers(iovs, count)));
    },
    fd_seek(fd, offset, whence, result) {
      const entry = descriptor(fd);
      const base = whence === 0 ? 0 : whence === 1 ? entry.position : entry.node.size ?? 0;
      const position = base + Number(offset);
      if (position < 0) throw new FileError(ERRNO.INVAL);
      entry.position = position;
      setSize(result, position);
    },
    fd_tell(fd, result) {
      setSize(result, descriptor(fd).position);
    },
    fd_sync() {},
    fd_datasync() {},
    fd_advise() {},
    fd_allocate() {},
    fd_filestat_get(fd, result) {
      if (fd <= 2) {
        bytes(result, 64).fill(0);
        return view().setUint8(Number(result) + 16, FILETYPE.CHARACTER_DEVICE);
      }
      writeStatus(result, descriptor(fd).node);
    },
    fd_filestat_set_size(fd, size) {
      const { node } = descriptor(fd);
      if (node.entries) throw new FileError(ERRNO.ISDIR);
      resize(node, Number(size));
    },
    fd_filestat_set_times(fd, _accessed, modified, flags) {
      setTimes(descriptor(fd).node, modified, flags);
    },
    fd_readdir(fd, buffer, length, cookie, result) {
      // entries: 24 bytes (next cookie, inode, name length, type), then the name; the
      // libc asks again from the last cookie when the buffer was too small
      const names = [...directory(fd).entries];
      const target = bytes(buffer, length);
      const v = view();
      let used = 0;
      for (let index = Number(cookie); index < names.length && used < target.length; index++) {
        const [name, node] = names[index];
        const encoded = encoder.encode(name);
        const entry = new Uint8Array(24 + encoded.length);
        const fields = new DataView(entry.buffer);
        fields.setBigUint64(0, BigInt(index + 1), true);
        fields.setBigUint64(8, BigInt(node.inode), true);
        fields.setUint32(16, encoded.length, true);
        fields.setUint8(20, fileType(node));
        entry.set(encoded, 24);
        const part = entry.subarray(0, Math.min(entry.length, target.length - used));
        target.set(part, used);
        used += part.length;
      }
      v.setBigUint64(Number(result), BigInt(used), true);
    },

    // --- paths, relative to an open directory ---
    path_open(fd, _lookupFlags, path, pathLength, openFlags, _rights, _inheriting, fdFlags, result) {
      // open flags: 1 = create, 2 = must be a directory, 4 = must not exist, 8 = truncate
      const from = directory(fd);
      const name = string(path, pathLength);
      let node = files.lookup(name, from);
      if (node === undefined) {
        if (!(openFlags & 1)) throw new FileError(ERRNO.NOENT, name);
        const parent = files.parent(name, from);
        node = files.node({ data: new Uint8Array(0), size: 0 });
        parent.directory.entries.set(parent.name, node);
        files.touch(parent.directory);
      } else if (openFlags & 4) {
        throw new FileError(ERRNO.EXIST, name);
      }
      if ((openFlags & 2) && !node.entries) throw new FileError(ERRNO.NOTDIR, name);
      if ((openFlags & 8) && !node.entries) resize(node, 0);
      open.set(nextDescriptor, { node, position: 0, append: (fdFlags & 1) !== 0 });
      view().setInt32(Number(result), nextDescriptor++, true);
    },
    path_filestat_get(fd, _flags, path, pathLength, result) {
      const name = string(path, pathLength);
      const node = files.lookup(name, directory(fd));
      if (node === undefined) throw new FileError(ERRNO.NOENT, name);
      writeStatus(result, node);
    },
    path_filestat_set_times(fd, _flags, path, pathLength, _accessed, modified, flags) {
      const name = string(path, pathLength);
      const node = files.lookup(name, directory(fd));
      if (node === undefined) throw new FileError(ERRNO.NOENT, name);
      setTimes(node, modified, flags);
    },
    path_create_directory(fd, path, pathLength) {
      const name = string(path, pathLength);
      const parent = files.parent(name, directory(fd));
      if (parent.directory.entries.has(parent.name)) throw new FileError(ERRNO.EXIST, name);
      parent.directory.entries.set(parent.name, files.node({ entries: new Map() }));
      files.touch(parent.directory);
    },
    path_remove_directory(fd, path, pathLength) {
      const name = string(path, pathLength);
      const parent = files.parent(name, directory(fd));
      const node = parent.directory.entries.get(parent.name);
      if (node === undefined) throw new FileError(ERRNO.NOENT, name);
      if (!node.entries) throw new FileError(ERRNO.NOTDIR, name);
      if (node.entries.size > 0) throw new FileError(ERRNO.NOTEMPTY, name);
      parent.directory.entries.delete(parent.name);
      files.touch(parent.directory);
    },
    path_unlink_file(fd, path, pathLength) {
      const name = string(path, pathLength);
      const parent = files.parent(name, directory(fd));
      const node = parent.directory.entries.get(parent.name);
      if (node === undefined) throw new FileError(ERRNO.NOENT, name);
      if (node.entries) throw new FileError(ERRNO.ISDIR, name);
      parent.directory.entries.delete(parent.name);
      files.touch(parent.directory);
    },
    path_rename(fd, path, pathLength, newFd, newPath, newPathLength) {
      const name = string(path, pathLength);
      const source = files.parent(name, directory(fd));
      const node = source.directory.entries.get(source.name);
      if (node === undefined) throw new FileError(ERRNO.NOENT, name);
      const target = files.parent(string(newPath, newPathLength), directory(newFd));
      const replaced = target.directory.entries.get(target.name);
      if (replaced?.entries && replaced.entries.size > 0) throw new FileError(ERRNO.NOTEMPTY, name);
      source.directory.entries.delete(source.name);
      target.directory.entries.set(target.name, node);
      files.touch(source.directory);
      files.touch(target.directory);
      node.changed = files.stamp();
    },
    // there are no links in this file system
    path_readlink() {
      throw new FileError(ERRNO.INVAL);
    },
    path_symlink() {
      throw new FileError(ERRNO.NOTSUP);
    },
    path_link() {
      throw new FileError(ERRNO.NOTSUP);
    },
  };

  // A call returns its error number; file operations report theirs by throwing.
  const imports = {};
  for (const [name, call] of Object.entries(calls)) {
    imports[`${name}_wasm64`] = (...args) => {
      try {
        call(...args);
        return ERRNO.SUCCESS;
      } catch (error) {
        if (error instanceof FileError) return error.errno;
        throw error;
      }
    };
  }
  return imports;
}

/** Whether the engine can suspend a wasm call (JavaScript Promise Integration). */
const CAN_SUSPEND = typeof WebAssembly.Suspending === 'function';

/** Thrown through the wasm stack of a Julia task that has finished, to unwind it. */
const TASK_FINISHED = Symbol('Julia task finished');

/**
 * Thrown through the wasm stacks of all suspended executions when the module is stopped
 * (`stop` of `instantiate`); the pending `julia.async` call rejects with it.
 */
export const STOPPED = Symbol('Julia stopped');

/**
 * The imports of the module `whisk`: what the runtime asks of its host beyond WASI
 * (substrate/src/whisk_host.h), namely waiting for events and switching between Julia
 * tasks.
 *
 * Both need the module's call to stop in the middle and continue later. That is only
 * possible for a call made through `julia.async` (a "promising" export): the engine
 * suspends its wasm stack while a promise returned here is pending. `host` is the state
 * shared with `instantiate`:
 *   call       the pending `julia.async` call ({ reject }), or null
 *   suspended  name of a suspended execution → { resolve, reject } of the promise it
 *              waits for: `resolve` continues it, `reject(reason)` throws `reason` in it
 *   wake       ends the current wait early, or null
 *   halt       ends the current wait by throwing its argument in it, or null
 *   start      begins a new execution (set once the module is instantiated)
 *   exports    the module's exports (set once the module is instantiated)
 *   onmessage  receives the messages Julia posts to the host
 *   made       what was added to the function table since the module started, in order
 *
 * The functions the host makes for the module (`make`) are part of its state as much as
 * its memory is: the memory holds their addresses. A module that starts from a
 * snapshot gets them made again, in the same order and so at the same places.
 */
function hostImports(host) {
  // A private word of shared memory to sleep on; nobody ever notifies it. Shared memory
  // exists only in cross-origin isolated pages (and in node).
  const sleeper = typeof SharedArrayBuffer === 'function' ? new Int32Array(new SharedArrayBuffer(4)) : null;

  // Julia's event loop has nothing to do for `timeout` milliseconds (negative: until
  // the host has an event for it).
  function wait(timeout) {
    if (host.call) {
      return new Promise((resolve, reject) => {
        const timer = timeout >= 0 ? setTimeout(() => host.wake(), timeout) : undefined;
        const end = (settle) => (reason) => {
          clearTimeout(timer);
          host.wake = host.halt = null;
          settle(reason);
        };
        host.wake = end(resolve);
        host.halt = end(reject);
      });
    }
    // A plain call cannot give control back to the host, so it sleeps right here,
    // which a wait without limit would do forever.
    if (timeout < 0)
      throw new Error('Julia is waiting for an event, which can only arrive in a call made through julia.async');
    try {
      Atomics.wait(sleeper, 0, 0, timeout);
    } catch {
      // no shared memory, or a browser's main thread, which may not block in Atomics.wait
      for (const end = performance.now() + timeout; performance.now() < end;);
    }
  }

  // Julia switches tasks: the calling execution stops under the name `self` (0n: it
  // is finished) and another one continues, either the suspended one named `target` or
  // a new one calling the function `entry` on the stack at `stackPointer`.
  function switchTo(self, target, entry, stackPointer) {
    if (!host.call)
      throw new Error('Julia switched to another task, which is only possible in a call made through julia.async');
    const continued = self === 0n ? undefined :
      new Promise((resolve, reject) => host.suspended.set(self, { resolve, reject }));
    // The other execution continues in a microtask of its own, after this one has
    // stopped. Starting it from here would nest it inside this call.
    if (entry !== 0n) {
      queueMicrotask(() => host.start(entry, stackPointer));
    } else {
      const { resolve } = host.suspended.get(target);
      host.suspended.delete(target);
      resolve();
    }
    if (self === 0n) throw TASK_FINISHED;
    return continued;
  }

  // The interpreter needs to call C functions of the type `signature` (a string in the
  // module's memory). Returns the trampoline's index in the function table, which is
  // what a C function pointer is.
  const decoder = new TextDecoder();
  const make = {
    trampoline(letters) {
      const { memory, __indirect_function_table: table } = host.exports;
      const module = new WebAssembly.Module(trampolineModule(letters, wideTable(table)));
      const instance = new WebAssembly.Instance(module, { env: { memory, table } });
      return appendToTable(table, instance.exports.call);
    },
    callback(letters, record, invoke, getStackPointer, setStackPointer) {
      const { memory, __indirect_function_table: table } = host.exports;
      const module = new WebAssembly.Module(
        callbackModule(letters, BigInt(record), invoke, getStackPointer, setStackPointer, wideTable(table)));
      const instance = new WebAssembly.Instance(module, { env: { memory, table } });
      return appendToTable(table, instance.exports.call);
    },
    reserve(count) {
      const table = host.exports.__indirect_function_table;
      return BigInt(table.grow(wideTable(table) ? BigInt(count) : Number(count)));
    },
    // `places` lists, for the functions the module imports, where they are in the
    // table. An empty slot belongs to a function that is still being compiled; the
    // module refers to it by its address only, so anything will do for the import.
    load(bytes, places) {
      const { memory, __indirect_function_table: table } = host.exports;
      const module = new WebAssembly.Module(bytes);
      const env = {};
      let next = 0;
      for (const { name, kind } of WebAssembly.Module.imports(module)) {
        if (kind === 'function') {
          const place = BigInt(places[next++]);
          env[name] = table.get(wideTable(table) ? place : Number(place)) ??
            (() => { throw new Error(`${name} was called before it was loaded`); });
        } else if (kind === 'memory') {
          env[name] = memory;
        } else if (kind === 'table') {
          env[name] = table;
        } else {
          // the stack pointer, and the tag of the exception that longjmp is made of
          if (!(name in host.exports))
            throw new Error(`the Julia module does not export ${name}`);
          env[name] = host.exports[name];
        }
      }
      new WebAssembly.Instance(module, { env });
    },
  };
  // Make what `step` says ([kind, arguments...]), and remember it (for a snapshot).
  host.make = (step) => {
    const result = make[step[0]](...step.slice(1));
    if (host.remember) host.made.push(step);
    return result;
  };
  const needsTable = (what) => {
    if (!host.exports.__indirect_function_table)
      throw new Error(`this module was not built to ${what} (its function table is not exported)`);
  };
  function trampoline(signature, length) {
    needsTable('make foreign calls from interpreted code');
    const letters = decoder.decode(new Uint8Array(host.exports.memory.buffer, Number(signature), Number(length)));
    return host.make(['trampoline', letters]);
  }

  // The interpreter makes a C function out of a Julia function (`@cfunction`): of the
  // type `signature`, calling the runtime's `invoke` for the callback `record`. Returns
  // its index in the function table.
  function callback(signature, length, record, invoke, getStackPointer, setStackPointer) {
    needsTable('make C functions from interpreted code');
    const letters = decoder.decode(new Uint8Array(host.exports.memory.buffer, Number(signature), Number(length)));
    // (`record` is an address: kept as text, which a snapshot can be written with)
    return host.make(['callback', letters, String(record), Number(invoke), Number(getStackPointer), Number(setStackPointer)]);
  }

  // Julia posts a message to the host (WhiskHost.post): the bytes are copied out of the
  // module's memory, which Julia may reuse as soon as this returns.
  function post(pointer, length) {
    host.onmessage(new Uint8Array(host.exports.memory.buffer, Number(pointer), Number(length)).slice());
  }

  // Julia publishes bytes of the media type `type` for the page to load
  // (WhiskHost.object_url): as an object URL, which every page and worker of this
  // origin can load for as long as this one lives. The URL is written to `result`, its
  // length returned; a URL longer than `capacity` is not written.
  const encoder = new TextEncoder();
  function url(data, length, type, typeLength, result, capacity) {
    const { memory } = host.exports;
    const content = new Uint8Array(memory.buffer, Number(data), Number(length)).slice();
    const mediaType = decoder.decode(new Uint8Array(memory.buffer, Number(type), Number(typeLength)));
    const address = encoder.encode(URL.createObjectURL(new Blob([content], { type: mediaType })));
    if (address.length <= Number(capacity)) new Uint8Array(memory.buffer, Number(result), address.length).set(address);
    return BigInt(address.length);
  }

  // Julia calls the page's JavaScript functions (substrate/src/whisk_js.c), those given
  // to `instantiate` as `functions`: it asks for one by name once and then calls it by
  // its number. A function gets the numbers Julia passed as its arguments and returns a
  // number (`undefined` counts as 0). Text crosses as an address and a length, which the
  // function reads with `this.text(address, length)`; `this.array(Int32Array, address,
  // length)` views the module's memory without copying. A call allocates nothing: the
  // views of the memory are made again only when it has grown.
  const called = [];
  let numbers = new Float64Array(0), bytes = new Uint8Array(0);
  function views() {
    const { buffer } = host.exports.memory;
    if (numbers.buffer !== buffer) {
      numbers = new Float64Array(buffer);
      bytes = new Uint8Array(buffer);
    }
  }
  const reader = {
    // (short ASCII text, which most text of a page is, without a TextDecoder)
    text(address, length) {
      views();
      if (length <= 32) {
        let text = '';
        for (let i = address; i < address + length; i++) {
          const byte = bytes[i];
          if (byte > 127) return decoder.decode(bytes.subarray(address, address + length));
          text += String.fromCharCode(byte);
        }
        return text;
      }
      return decoder.decode(bytes.subarray(address, address + length));
    },
    array: (type, address, length) => new type(host.exports.memory.buffer, address, length),
  };
  function hostFunction(name, length) {
    const named = decoder.decode(new Uint8Array(host.exports.memory.buffer, Number(name), Number(length)));
    const found = host.functions[named];
    if (typeof found !== 'function') return -1;
    called.push(found);
    return called.length - 1;
  }
  function call(index, args, count) {
    views();
    const f = called[index], i = Number(args) / 8;
    switch (Number(count)) {
      case 0: return f.call(reader) ?? 0;
      case 1: return f.call(reader, numbers[i]) ?? 0;
      case 2: return f.call(reader, numbers[i], numbers[i + 1]) ?? 0;
      case 3: return f.call(reader, numbers[i], numbers[i + 1], numbers[i + 2]) ?? 0;
      case 4: return f.call(reader, numbers[i], numbers[i + 1], numbers[i + 2], numbers[i + 3]) ?? 0;
      default: return f.apply(reader, numbers.subarray(i, i + Number(count))) ?? 0;
    }
  }

  // Julia compiled code at run time (a module with LLVM in it; substrate/compiler/
  // whisk_link.cpp). Each piece is a wasm module of its own that shares the memory, the
  // function table and the stack pointer of the Julia module. `reserve` makes room in the
  // table for its functions and returns the index of the first slot; the module puts
  // them there itself when it is instantiated.
  function reserve(count) {
    needsTable('load code at run time');
    return host.make(['reserve', String(count)]);
  }
  function load(bytes, length, functions, count) {
    const { memory } = host.exports;
    try {
      const places = Array.from(new BigUint64Array(memory.buffer, Number(functions), Number(count)), String);
      // (a copy only if it is remembered: the engine compiles from a copy of its own)
      const code = new Uint8Array(memory.buffer, Number(bytes), Number(length));
      host.make(['load', host.remember ? code.slice() : code, places]);
      return 0;
    } catch (error) {
      console.error(`Code that Julia compiled could not be loaded: ${error}`);
      return 1;
    }
  }

  if (!CAN_SUSPEND) {
    return {
      wait,
      trampoline,
      callback,
      post,
      url,
      function: hostFunction,
      call,
      reserve,
      load,
      switch() {
        throw new Error('Julia switched to another task, which needs JavaScript Promise Integration (WebAssembly.Suspending); this engine does not have it');
      },
    };
  }
  return {
    wait: new WebAssembly.Suspending(wait), switch: new WebAssembly.Suspending(switchTo),
    trampoline, callback, post, url, function: hostFunction, call, reserve, load,
  };
}

// --- call trampolines ---------------------------------------------------------------
// A wasm call states the type of its callee, so the interpreter's foreign calls
// (substrate/src/whisk_ffi.c) cannot be made by one fixed piece of code. For each
// signature it asks for a trampoline: a function `(target, arguments, result)` that
// loads the arguments from 8-byte slots at `arguments`, calls the function `target`
// with them, and stores what it returns at `result`. A trampoline is a wasm module of
// its own, about 80 bytes, sharing the memory and the function table of the Julia
// module; it is called through the table like any C function.

const VALUE_TYPE = { i: 0x7f, j: 0x7e, f: 0x7d, d: 0x7c };

// The function table of a 64-bit module has 32-bit indices when LLVM 18 linked it
// (Julia 1.12) and 64-bit ones from LLVM 19 on (Julia 1.13). A function pointer is
// 64 bits wide either way; what differs is the index a `call_indirect` takes, and the
// numbers JavaScript uses for such a table.
const wideTable = (table) => typeof table.length === 'bigint';

// Put `func` at the end of `table`; returns its index, which is its address as C sees it.
function appendToTable(table, func) {
  const index = table.grow(wideTable(table) ? 1n : 1);
  table.set(index, func);
  return BigInt(index);
}
// how a module imports the table: a table of functions of any size
const tableImport = (wide) => [0x01, 0x70, wide ? 0x04 : 0x00, 0x00];
// opcode and alignment (log2 of the size) of the load and the store of each value type
const LOAD = { i: [0x28, 2], j: [0x29, 3], f: [0x2a, 2], d: [0x2b, 3] };
const STORE = { i: [0x36, 2], j: [0x37, 3], f: [0x38, 2], d: [0x39, 3] };

// a signed number as the operand of a `const` instruction
function sleb(value) {
  let rest = BigInt(value);
  const bytes = [];
  for (;;) {
    const byte = Number(rest & 0x7fn);
    rest >>= 7n;
    const last = (rest === 0n && (byte & 0x40) === 0) || (rest === -1n && (byte & 0x40) !== 0);
    bytes.push(last ? byte : byte | 0x80);
    if (last) return bytes;
  }
}

function leb(value) {
  const bytes = [];
  do {
    const byte = value & 0x7f;
    value >>>= 7;
    bytes.push(value ? byte | 0x80 : byte);
  } while (value);
  return bytes;
}
const section = (id, content) => [id, ...leb(content.length), ...content];
const vector = (items) => [...leb(items.length), ...items.flat()];
const text = (string) => [...leb(string.length), ...Array.from(string, (c) => c.charCodeAt(0))];

/**
 * The binary of the trampoline for `signature`: the result's type letter (`v` for
 * none) followed by the parameters', with `i`, `j`, `f`, `d` for i32, i64, f32, f64.
 */
function trampolineModule(signature, wide) {
  const [result, ...params] = signature;
  const results = result === 'v' ? [] : [[VALUE_TYPE[result]]];
  const targetType = [0x60, ...vector(params.map((p) => [VALUE_TYPE[p]])), ...vector(results)];
  const trampolineType = [0x60, ...vector([[0x7e], [0x7e], [0x7e]]), ...vector([])];
  const body = [0x00];                                    // no locals
  if (result !== 'v') body.push(0x20, 2);                 // local.get 2: where the result goes
  params.forEach((p, k) => body.push(0x20, 1, ...LOAD[p], ...leb(8 * k)));
  body.push(0x20, 0);                                     // the target
  if (!wide) body.push(0xa7);                             // as a 32-bit index
  body.push(0x11, 0x00, 0x00);                            // call_indirect (type 0)
  if (result !== 'v') body.push(...STORE[result], 0x00);
  body.push(0x0b);
  return new Uint8Array([
    0x00, 0x61, 0x73, 0x6d, 0x01, 0x00, 0x00, 0x00,
    ...section(1, vector([targetType, trampolineType])),
    ...section(2, vector([
      [...text('env'), ...text('memory'), 0x02, 0x04, 0x00],        // a 64-bit memory of any size
      [...text('env'), ...text('table'), ...tableImport(wide)],
    ])),
    ...section(3, vector([[0x01]])),
    ...section(7, vector([[...text('call'), 0x00, 0x00]])),
    ...section(10, vector([[...leb(body.length), ...body]])),
  ]);
}

// The other direction, `@cfunction` in interpreted code: a C function that calls a Julia
// function. It has the wasm type `signature` (the type C calls it with), stores its
// arguments in 8-byte slots on the C stack, puts `record` (the runtime's description of
// the callback) into the slot before them, and calls the runtime's `invoke` with the
// address of the first argument; that slot then holds the result. `invoke` and the two
// functions that read and write the C stack pointer are given as table indices.
function callbackModule(signature, record, invoke, getStackPointer, setStackPointer, wide) {
  const [result, ...params] = signature;
  const results = result === 'v' ? [] : [[VALUE_TYPE[result]]];
  const i64 = [0x7e];
  const types = [
    [0x60, ...vector(params.map((p) => [VALUE_TYPE[p]])), ...vector(results)],   // 0: the function
    [0x60, ...vector([i64]), ...vector([])],                                      // 1: invoke
    [0x60, ...vector([]), ...vector([i64])],                                      // 2: read the stack pointer
    [0x60, ...vector([i64]), ...vector([])],                                      // 3: write it
  ];
  // the index as a constant of the table's index type (i64.const, i32.const)
  const callIndirect = (index, type) => [wide ? 0x42 : 0x41, ...sleb(index), 0x11, type, 0x00];
  const callerStack = params.length, frame = params.length + 1;                   // locals
  // the record, then one slot per argument, at least one for the result; 16-byte aligned
  const size = 16 * Math.ceil((1 + Math.max(params.length, 1)) / 2);
  const body = [
    0x01, 0x02, 0x7e,                                                             // two i64 locals
    ...callIndirect(getStackPointer, 2), 0x22, ...leb(callerStack),               // local.tee
    0x42, ...sleb(size), 0x7d, 0x22, ...leb(frame),                               // i64.sub, local.tee
    ...callIndirect(setStackPointer, 3),
    0x20, ...leb(frame), 0x42, ...sleb(record), ...STORE.j, 0x00,
  ];
  params.forEach((p, k) => body.push(0x20, ...leb(frame), 0x20, ...leb(k), ...STORE[p], ...leb(8 + 8 * k)));
  body.push(0x20, ...leb(frame), 0x42, 8, 0x7c, ...callIndirect(invoke, 1));      // invoke(frame + 8)
  if (result !== 'v') body.push(0x20, ...leb(frame), ...LOAD[result], 8);
  body.push(0x20, ...leb(callerStack), ...callIndirect(setStackPointer, 3), 0x0b);
  return new Uint8Array([
    0x00, 0x61, 0x73, 0x6d, 0x01, 0x00, 0x00, 0x00,
    ...section(1, vector(types)),
    ...section(2, vector([
      [...text('env'), ...text('memory'), 0x02, 0x04, 0x00],
      [...text('env'), ...text('table'), ...tableImport(wide)],
    ])),
    ...section(3, vector([[0x00]])),
    ...section(7, vector([[...text('call'), 0x00, 0x00]])),
    ...section(10, vector([[...leb(body.length), ...body]])),
  ]);
}

/**
 * The exports of the module as functions that return promises: `julia.async`. A call
 * made this way may wait for events and run other Julia tasks before it returns. One
 * such call can be pending at a time.
 */
function asyncExports(exports, host) {
  const wrap = (name) => {
    const promising = WebAssembly.promising(exports[name]);
    return (...args) => {
      if (host.call) throw new Error(`Julia is still running an earlier call; await it before calling ${name}`);
      return new Promise((resolve, reject) => {
        const settle = (finish) => (value) => {
          host.call = null;
          finish(value);
        };
        // an error in any Julia task fails the call (see `start` in instantiate)
        host.call = { reject: settle(reject) };
        promising(...args).then(settle(resolve), settle(reject));
      });
    };
  };
  return new Proxy({}, {
    get(wrapped, name) {
      if (!(name in wrapped) && typeof exports[name] === 'function') wrapped[name] = wrap(name);
      return wrapped[name];
    },
  });
}

/** Buffer output per stream and hand complete lines to console.log / console.error. */
function consoleOutput() {
  const pending = { 1: '', 2: '' };
  return (fd, text) => {
    const lines = (pending[fd] + text).split('\n');
    pending[fd] = lines.pop();
    for (const line of lines) (fd === 1 ? console.log : console.error)(line);
  };
}

/**
 * Compile and instantiate a Whisk module and start the Julia runtime.
 *
 * @param {BufferSource|WebAssembly.Module} wasm  the module
 * @param {object} [options]
 * @param {(fd: number, text: string) => void} [options.output]  receives stdout/stderr
 * @param {FileSystem} [options.files]  the module's file system (default: an empty one)
 * @param {object} [options.environment]  the module's environment variables
 * @param {(message: Uint8Array) => void} [options.onmessage]  receives the messages the
 *        Julia program posts (`WhiskHost.post`)
 * @param {object} [options.env]  functions for the module's `env` imports (JS callbacks
 *        the Julia program declared)
 * @param {boolean} [options.init=true]  start the Julia runtime now; with `false` it
 *        starts on the first call of an exported Julia function
 * @param {Uint8Array|Function} [options.data]  the module's data, for a module that
 *        comes without its data segments (`Whisk.separate_data`): the first bytes of its
 *        memory, or a function that writes them into the memory it is given
 * @param {{memory: Uint8Array|AsyncIterable<Uint8Array>|Function, size: number, made: Array}} [options.snapshot]
 *        the state of a module of the same code that had already started (what its
 *        `snapshot()` returned, or what `Whisk.snapshot` wrote of it): this one
 *        continues where that one was, without starting the runtime or loading
 *        anything again. `files` has to be the file system of that moment (the
 *        snapshot's `files`, unpacked), and `environment` is what it was then.
 *        `memory` may arrive in pieces, of `size` bytes in all, or be a function that
 *        fills the memory it is given (`beginDownload`).
 * @param {boolean} [options.remember=true]  keep what the host makes for the module
 *        (functions in its table, code Julia compiled at run time), which a snapshot
 *        makes again. A module that is never snapshotted can skip keeping these records.
 * @param {Object<string, Function>} [options.functions]  JavaScript functions Julia may
 *        call by name (`WhiskHost.js_function`, `WhiskHost.js_call`). Only a module on
 *        the page's own thread reaches the page's document this way.
 * @returns {Promise<{instance: WebAssembly.Instance, exports: object, async: object,
 *        memory: WebAssembly.Memory, files: FileSystem, wake: Function}>}
 *   `exports` are the module's functions as plain calls: fastest, but such a call
 *   cannot wait for events or run other Julia tasks (`@async`, `Channel`, a `Timer`
 *   callback). `async` has the same functions returning promises, which can.
 *   `post(bytes)` sends a message to the Julia program (`WhiskHost.messages`); it can
 *   be called at any time, also while an `async` call is pending, which is how a
 *   program that never returns is talked to.
 *   `wake(handle)` signals the `Base.AsyncCondition` whose handle address is `handle`.
 *   `snapshot()` is the module's state for `options.snapshot`: `{ memory, size, made,
 *   files }`, with `files` the file system as an archive. It can be taken between calls
 *   while no Julia task waits for anything and no file is open: the stack of a waiting
 *   task is the engine's and cannot be kept. What the host itself holds for the module
 *   is not part of it (URLs it made, messages on their way), and a program that
 *   continues from a snapshot draws the same random numbers as every other one that
 *   does, until it seeds its generators again.
 *   `stop()` ends the module's suspended executions: every Julia task that waits, and
 *   the pending `async` call, which rejects with `STOPPED`. The module is not to be
 *   called afterwards. A page that is gone has to do this: the engine keeps a suspended
 *   wasm stack, and through it the module's memory and code, until the page's process
 *   ends, which can take many more pages of the same site (`JuliaPage` does it).
 */
export async function instantiate(wasm, options = {}) {
  const { output = consoleOutput(), files = new FileSystem(), environment = {}, env = {}, init = true,
          onmessage = () => {}, remember = true, functions = {} } = options;
  const module = wasm instanceof WebAssembly.Module ? wasm : await WebAssembly.compile(wasm);
  let memory;
  files.mkdir('/tmp');                 // Julia's tempdir(), which it expects to exist
  const open = new Map();
  const wasi = wasiImports(() => memory, output, files, environment, open);
  // Any other WASI call the module imports (sockets, polling) is not available.
  for (const imp of WebAssembly.Module.imports(module)) {
    if (imp.module === 'wasi_snapshot_preview1' && !(imp.name in wasi))
      wasi[imp.name] = () => ERRNO.NOSYS;
  }
  const host = { call: null, suspended: new Map(), wake: null, halt: null, start: null, exports: null, onmessage, made: [],
                 remember, functions };
  const instance = await WebAssembly.instantiate(module, {
    wasi_snapshot_preview1: wasi, whisk: hostImports(host), env,
  });
  const { exports } = instance;
  host.exports = exports;
  memory = exports.memory;
  // (a module without Julia's runtime has no tasks to switch between)
  if (CAN_SUSPEND && exports.whisk_fiber_start) {
    const start = WebAssembly.promising(exports.whisk_fiber_start);
    // A task's execution ends by being unwound (TASK_FINISHED, or STOPPED for all of
    // them). Anything else it throws is an error of the whole call: a trap, or Julia's exit().
    host.start = (entry, stackPointer) => start(entry, stackPointer).catch((error) => {
      if (error !== TASK_FINISHED && error !== STOPPED) host.call?.reject(error);
    });
  }
  if (options.snapshot) {
    await restore(options.snapshot, memory, host);
  } else {
    if (options.data) await place(options.data, memory);
    exports._initialize();
    if (init) exports.ijl_init_with_image_handle(0n);
  }
  const snapshot = () => {
    if (!remember) throw new Error('this module does not remember what the host made for it (remember: false)');
    if (host.call) throw new Error('a snapshot can only be taken between calls');
    if (host.suspended.size > 0)
      throw new Error(`${host.suspended.size} Julia tasks are waiting for something: their stacks cannot be part of a snapshot`);
    // (the root directory is always open)
    if (open.size > 1) throw new Error(`the module has ${open.size - 1} files open, which a snapshot does not keep`);
    const bytes = new Uint8Array(memory.buffer).slice();
    return { memory: bytes, size: bytes.length, made: host.made.slice(), files: files.pack() };
  };
  const wake = (handle) => {
    exports.uv_async_send(handle);
    host.wake?.();
  };
  // These exports only queue the message and flag the event loop, so they may run
  // while the module is suspended in a wait, which is then ended.
  const post = (bytes) => {
    const data = exports.whisk_message_buffer(BigInt(bytes.length));
    new Uint8Array(memory.buffer, Number(data), bytes.length).set(bytes);
    exports.whisk_message_deliver(data);
    host.wake?.();
  };
  // The engine keeps the stack of a suspended execution for as long as its thread
  // lives, whether anything could still continue it or not, and with it the module's
  // memory and code. Stopping unwinds them all.
  const stop = () => {
    const suspended = [...host.suspended.values()];
    host.suspended.clear();
    for (const { reject } of suspended) reject(STOPPED);
    host.halt?.(STOPPED);
  };
  return { instance, exports, async: CAN_SUSPEND ? asyncExports(exports, host) : undefined, memory, files, wake, post,
           snapshot, stop };
}

// Put `bytes` at the start of `memory`: the bytes themselves, or a function that
// writes them into the array it is given (a download that was begun before there was a
// memory to put it in, a file that is read into it).
async function place(bytes, memory) {
  if (bytes instanceof Uint8Array) new Uint8Array(memory.buffer).set(bytes);
  else await bytes(new Uint8Array(memory.buffer));
}

// Put a module that was just instantiated into the state of `snapshot`: its memory as
// it was, and the functions the host had made for it, at the same places in the table.
async function restore(snapshot, memory, host) {
  const missing = snapshot.size - memory.buffer.byteLength;
  if (missing > 0) {
    const pages = Math.ceil(missing / 65536);
    memory.grow(growArgument(memory, pages));
  }
  if (snapshot.memory instanceof Uint8Array || typeof snapshot.memory === 'function') {
    await place(snapshot.memory, memory);
  } else {
    let offset = 0;
    for await (const piece of snapshot.memory) {
      new Uint8Array(memory.buffer).set(piece, offset);
      offset += piece.length;
    }
    if (offset !== snapshot.size) throw new Error(`the memory of the snapshot has ${offset} bytes, and it should have ${snapshot.size}`);
  }
  // (in a list that was written to a file, code that Julia compiled is base64)
  const bytes = (text) => Uint8Array.from(atob(text), (character) => character.charCodeAt(0));
  for (const step of snapshot.made)
    host.make(step.map((part) => (typeof part?.base64 === 'string' ? bytes(part.base64) : part)));
}

// How many pages to grow `memory` by, as the number its `grow` takes: a BigInt for a
// 64-bit memory.
function growArgument(memory, pages) {
  try {
    memory.grow(0n);
    return BigInt(pages);
  } catch {
    return pages;
  }
}

/**
 * A file that a static host serves compressed and in parts, as `Whisk.publish` writes
 * it: `url` is that of its list, `<name>.parts.json`. Wherever the loader takes the URL
 * of a file, it takes this as well:
 *
 *   new JuliaWorker(parts('kernel.wasm.parts.json'), { files: parts('kernel.tar.parts.json') })
 */
export function parts(url) {
  return { parts: url };
}

/**
 * Where the parts of files are kept that this origin has downloaded (Cache Storage),
 * or undefined where there is no such store: in node, and in a page that is not served
 * securely.
 */
async function partStore() {
  if (typeof caches === 'undefined') return undefined;
  const store = await answered(caches.open('whisk-parts')).catch((error) => {
    console.warn(`Whisk: the parts of this page will not be kept for the next visit: ${error}`);
    return undefined;
  });
  if (store === null) console.warn('Whisk: the store of downloaded parts does not answer; this visit downloads them');
  return store ?? undefined;
}

/**
 * What `request` to the store of parts resolves to, or null if it has not answered
 * after `milliseconds`. The store is the browser's, and a browser can keep one
 * waiting without end (when another of its processes holds the store's files): a page
 * should then load as if there were no store, not wait with it.
 */
function answered(request, milliseconds = 3000) {
  return Promise.race([request, new Promise((resolve) => setTimeout(resolve, milliseconds, null))]);
}

/**
 * A download that failed in a way that may be over a moment later: the server could not
 * answer just now, or nothing arrived any more. (`fetch` reports a connection that
 * failed or ended with a `TypeError`, which is taken the same way.)
 */
class Interrupted extends Error {}

/**
 * The response to `fetch(url, options)`. One that is not a success is an error: an
 * `Interrupted` if the server may well answer the next time.
 */
async function requested(url, options) {
  const response = await fetch(url, options);
  if (response.ok) return response;
  const briefly = [408, 425, 429, 500, 502, 503, 504].includes(response.status);
  throw new (briefly ? Interrupted : Error)(`${response.url}: ${response.status} ${response.statusText}`);
}

// Count `bytes` that arrived for a download in `progress`, and tell about it.
function count(progress, bytes) {
  progress.received += bytes;
  progress.heard = performance.now();
  progress.report?.();
}

// Watch the try of a download that `control` can give up, one of those that count in
// `progress`: when nothing has arrived for any of them for `quiet` milliseconds, they
// are all given up, at the same moment. (Each on its own would not do: a server sends
// the files a page asked for at once one after the other, so most of them wait for a
// long time while all is well, and of several that are stuck each would be found only
// after the one before it had arrived.) Returns the function that ends the watch.
function watch(progress, control, quiet) {
  progress.heard = performance.now();
  progress.open ??= new Set();
  progress.open.add(control);
  progress.watching ??= setInterval(() => {
    const silent = performance.now() - progress.heard;
    if (silent <= quiet) return;
    for (const open of progress.open) open.abort(new Interrupted(`nothing arrived for ${(silent / 1000).toFixed(1)} s`));
  }, Math.min(1000, quiet / 4));
  return () => {
    progress.open.delete(control);
    if (progress.open.size > 0) return;
    clearInterval(progress.watching);
    progress.watching = undefined;
  };
}

/**
 * What `attempt(signal, arrived)` resolves to: one try to download `name`, which gives
 * `signal` to its `fetch` and calls `arrived(bytes)` for what it gets. A try that fails
 * in a way that may be over a moment later is repeated, `tries` times in all: the
 * connection failed or ended, or the server could not answer just now. So is a try
 * during which nothing arrives for `quiet` milliseconds, neither for it nor for any
 * other download that counts in `progress` (`watch`): a connection can stay open and
 * silent without end, and a page that waits for it does so too.
 */
async function persistently(attempt, progress, name, { tries = 4, quiet = 15000 } = {}) {
  for (let number = 1; ; number++) {
    const control = new AbortController();
    const unwatch = watch(progress, control, quiet);
    let counted = 0;
    let failure;
    try {
      return await attempt(control.signal, (bytes) => { counted += bytes; count(progress, bytes); });
    } catch (error) {
      // (a try that was given up fails with an error of the engine's: the reason is this one's)
      failure = control.signal.aborted ? control.signal.reason : error;
    } finally {
      unwatch();
    }
    // what this try counted has not arrived after all
    progress.received -= counted;
    progress.report?.();
    if (!(failure instanceof Interrupted || failure instanceof TypeError)) throw failure;
    if (number === tries) throw new Error(`${name} could not be downloaded in ${tries} tries: ${failure.message}`, { cause: failure });
    console.warn(`Whisk: ${name} is downloaded again: ${failure.message}`);
    await new Promise((resolve) => setTimeout(resolve, Math.min(quiet, 500 * 2 ** (number - 1))));
  }
}

/**
 * The bytes of `part` of a file in parts, whose list is at the URL `base`: from `store`
 * if the part is there, else downloaded (`persistently`, with `options`), checked
 * against the hash its list gives it, and put there. A part is kept under its hash, so
 * one that changed is not found, and one that did not change is never downloaded again.
 */
async function partBytes(part, base, store, progress, options) {
  const url = new URL(part.name, base);
  // a list written by an older Whisk gives no hashes: its parts are downloaded each time
  if (part.hash) url.search = part.hash;
  const kept = part.hash && store ? await answered(store.match(url)) : undefined;
  if (kept) {
    const bytes = new Uint8Array(await kept.arrayBuffer());
    count(progress, bytes.length);
    return bytes;
  }
  const bytes = await persistently(async (signal, arrived) => {
    const response = await requested(url, { signal });
    const bytes = new Uint8Array(part.size);
    let length = 0;
    for (const reader = response.body.getReader(); ;) {
      const { done, value } = await reader.read();
      if (done) break;
      if (length + value.length > bytes.length) throw new Error(`${url} is larger than its list says`);
      bytes.set(value, length);
      length += value.length;
      arrived(value.length);
    }
    return bytes.subarray(0, length);
  }, progress, part.name, options);
  if (!part.hash) return bytes;
  const digest = Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256', bytes)),
                            (byte) => byte.toString(16).padStart(2, '0')).join('');
  // the page was published again between the download of the list and of this part
  if (digest !== part.hash) throw new Error(`${url} is not the file its list names: load the page again`);
  // not waited for: the part is used whether or not the store takes it
  store?.put(url, new Response(bytes, { headers: { 'Content-Type': 'application/octet-stream' } }))
    .catch((error) => console.warn(`Whisk: ${part.name} is not kept for the next visit: ${error}`));
  return bytes;
}

/** Remove from `store` the earlier versions of the `parts` of the list at `base`. */
async function forgetOldParts(parts, base, store) {
  const current = new Map(parts.map((part) => [new URL(part.name, base).href, `?${part.hash}`]));
  for (const request of await store.keys()) {
    const url = new URL(request.url);
    const search = url.search;
    url.search = '';
    if (current.has(url.href) && current.get(url.href) !== search) await store.delete(request);
  }
}

/**
 * Download `source`: a URL, or a file in parts (see `parts`), which is put together
 * and decompressed while it arrives. Resolves to a Response with the media type `type`.
 *
 * Of a file in parts, only the list is always fetched. In a browser, a part that this
 * origin downloaded before is read from its Cache Storage, where every downloaded part
 * is kept under the hash its list gives it: opening the page again, in any tab, loads
 * what changed since and nothing else.
 *
 * `progress` (optional) is `{ received, total }`, counted in the bytes of the parts:
 * their sizes are added to `total` as soon as their list is known, what has arrived
 * (or was read from the store) to `received`. `progress.report?.()` is called after
 * every change.
 *
 * A part whose download fails on the way, or stops arriving, is downloaded again:
 * `options` are `{ tries, quiet }`, how often at most (4) and after how many
 * milliseconds without anything arriving (15000).
 */
export async function download(source, type, progress = { received: 0, total: 0 }, options = {}) {
  if (typeof source === 'string') return fetch(source);
  const { list, pending } = await requestParts(source, progress, options);
  return new Response(inOrder(list, pending), { headers: { 'Content-Type': type } });
}

// What `use` makes of the Response that `download` resolves to. If a part of the file
// fails, so does this, with the error of the part: the reader of a response reports a
// body that failed in words of its own, which do not say what happened.
async function downloaded(source, type, progress, use) {
  if (typeof source === 'string') return use(await fetch(source));
  const { list, pending } = await requestParts(source, progress);
  const failed = new Promise((_, reject) => pending.forEach((part) => part.catch(reject)));
  return Promise.race([use(new Response(inOrder(list, pending), { headers: { 'Content-Type': type } })), failed]);
}

// The file that `list` describes, as one stream, from the `pending` bytes of its parts.
function inOrder(list, pending) {
  let next = 0;
  const nextPart = async () => {
    const bytes = await pending[next];
    pending[next++] = null;
    return bytes;
  };
  if (!list.apart) {
    // the parts as they are, one after the other: together they are one compressed file
    const joined = new ReadableStream({
      async pull(controller) {
        if (next === pending.length) return controller.close();
        controller.enqueue(await nextPart());
      },
    });
    return list.compression ? joined.pipeThrough(new DecompressionStream(list.compression)) : joined;
  }
  // Parts that were compressed on their own are decompressed one after the other
  // here, where the bytes are wanted in order (`beginDownload` does it side by side).
  let current;
  return new ReadableStream({
    async pull(controller) {
      for (;;) {
        if (!current) {
          if (next === pending.length) return controller.close();
          current = decompressed(await nextPart(), list.compression).getReader();
        }
        const { done, value } = await current.read();
        if (!done) return controller.enqueue(value);
        current = undefined;
      }
    },
  });
}

/** `bytes`, compressed as `compression` names it, as a stream of what they were. */
function decompressed(bytes, compression) {
  return new Blob([bytes]).stream().pipeThrough(new DecompressionStream(compression));
}

// The list of the file in parts `source`, and its parts, all asked for at once:
// `{ list, pending }`, with a promise of the bytes of each part.
async function requestParts(source, progress, options = {}) {
  // the list says what the file is now, so it is never taken from the HTTP cache unchecked
  const list = await persistently(async (signal) => (await requested(source.parts, { cache: 'no-cache', signal })).json(),
                                  progress, source.parts, options);
  progress.total += list.parts.reduce((sum, part) => sum + part.size, 0);
  progress.report?.();
  const base = new URL(source.parts, globalThis.location?.href);
  const store = await partStore();
  const pending = list.parts.map((part) => partBytes(part, base, store, progress, options));
  // a part that fails is reported when its turn comes
  pending.forEach((part) => part.catch(() => {}));
  if (store && list.parts.every((part) => part.hash)) {
    const forget = () => forgetOldParts(list.parts, base, store)
      .catch((error) => console.warn(`Whisk: earlier parts of ${source.parts} stay in the store: ${error}`));
    // once the file is complete; if it is not, nothing is forgotten
    Promise.all(pending).then(forget, () => {});
  }
  return { list, pending };
}

/**
 * Start to download `source` (a URL, or a file in parts) for a place that does not
 * exist yet: returns the function that puts the file into `target`, a `Uint8Array` of
 * its size, once there is one. That is how the memory of a snapshot gets into the
 * memory of a module, which has to be compiled first.
 *
 * Parts that were compressed on their own (`Whisk.publish` with `apart`) are
 * decompressed side by side, each to its own place in `target`. `progress` and
 * `options` are those of `download`.
 */
export function beginDownload(source, progress = { received: 0, total: 0 }, options = {}) {
  const copy = async (stream, target, offset) => {
    for await (const piece of stream) {
      target.set(piece, offset);
      offset += piece.length;
    }
    return offset;
  };
  if (typeof source === 'string') {
    const response = fetch(source);
    response.catch(() => {});
    return async (target) => { await copy((await response).body, target, 0); };
  }
  const asked = requestParts(source, progress, options);
  asked.catch(() => {});
  return async (target) => {
    const { list, pending } = await asked;
    if (!list.apart) {
      await copy(inOrder(list, pending), target, 0);
      return;
    }
    // Decompressing takes a processor for as long as it lasts: in workers of their own,
    // the parts take several at a time. (Without workers, as in node, one after the other.)
    const helpers = typeof Worker === 'function' ? inflaters(Math.min(globalThis.navigator?.hardwareConcurrency ?? 4, 6, list.parts.length)) : null;
    try {
      await Promise.all(list.parts.map(async (part, index) => {
        const bytes = await pending[index];
        pending[index] = null;
        if (helpers) {
          const inflated = await helpers.inflate(bytes, list.compression, part.length);
          target.set(inflated, part.offset);
          return;
        }
        const end = await copy(decompressed(bytes, list.compression), target, part.offset);
        if (end !== part.offset + part.length) throw new Error(`${part.name} does not hold the ${part.length} bytes its list names`);
      }));
    } finally {
      helpers?.close();
    }
  };
}

// `count` workers that decompress: `inflate(bytes, compression, length)` resolves to
// the `length` bytes that `bytes` are the compressed form of. Each worker does one piece
// at a time; what is asked of them meanwhile waits its turn.
function inflaters(count) {
  const source = `
    onmessage = async ({ data: { bytes, compression, length } }) => {
      try {
        const inflated = new Uint8Array(length);
        let offset = 0;
        for await (const piece of new Blob([bytes]).stream().pipeThrough(new DecompressionStream(compression))) {
          inflated.set(piece, offset);
          offset += piece.length;
        }
        if (offset !== length) throw new Error('a part holds ' + offset + ' bytes, and its list names ' + length);
        postMessage({ inflated }, [inflated.buffer]);
      } catch (error) {
        postMessage({ error: String(error) });
      }
    };`;
  const url = URL.createObjectURL(new Blob([source], { type: 'text/javascript' }));
  const idle = Array.from({ length: count }, () => new Worker(url));
  const all = idle.slice();
  const waiting = [];
  const next = () => {
    while (idle.length > 0 && waiting.length > 0) {
      const worker = idle.pop();
      const { message, resolve, reject } = waiting.shift();
      worker.onmessage = ({ data }) => {
        idle.push(worker);
        if (data.error) reject(new Error(data.error));
        else resolve(data.inflated);
        next();
      };
      worker.onerror = (event) => reject(new Error(event.message));
      worker.postMessage(message);
    }
  };
  return {
    inflate(bytes, compression, length) {
      return new Promise((resolve, reject) => {
        waiting.push({ message: { bytes, compression, length }, resolve, reject });
        next();
      });
    },
    close() {
      all.forEach((worker) => worker.terminate());
      URL.revokeObjectURL(url);
    },
  };
}

// Load the module that a `JuliaWorker` or a `JuliaPage` was made with (`data`: `wasm`,
// `files`, `snapshot`, `init`, `environment`; each source as bytes, a URL or `parts(url)`),
// telling `report(received, total)` how much of it has arrived, at most ten times a
// second and at its end. `options` are those of `instantiate`.
async function loadModule(data, report, options) {
  // what is downloaded, as a URL or in parts; anything else is the bytes themselves
  const remote = (source) => typeof source === 'string' || typeof source?.parts === 'string';
  const progress = { received: 0, total: 0, told: 0 };
  progress.report = () => {
    const now = performance.now();
    if (now - progress.told < 100 && progress.received < progress.total) return;
    progress.told = now;
    report(progress.received, progress.total);
  };
  // The memory of a snapshot is the largest download, and is asked for at once like
  // the others. It is read when the module exists, straight into its memory.
  const memory = data.snapshot && beginDownload(data.snapshot.memory, progress);
  const [module, archive, made] = await Promise.all([
    remote(data.wasm) ? downloaded(data.wasm, 'application/wasm', progress, (response) => WebAssembly.compileStreaming(response)) : data.wasm,
    remote(data.files) ? downloaded(data.files, 'application/x-tar', progress, (response) => response.arrayBuffer()) : data.files,
    data.snapshot && persistently(async (signal) => (await requested(data.snapshot.made, { cache: 'no-cache', signal })).json(),
                                  progress, data.snapshot.made),
  ]);
  const files = new FileSystem();
  if (archive) files.unpack(new Uint8Array(archive));
  const snapshot = made && { memory, size: made.size, made: made.made };
  return instantiate(module, { ...options, init: data.init, files, environment: data.environment, snapshot });
}

// Call the module's function as `JuliaWorker.call` describes it (`data`: `name`, `args`,
// `read`): `{ value, transfer }`, with what a copy of the result is to be moved in.
async function callModule(julia, data) {
  const encoder = new TextEncoder();
  const strings = [];
  const args = data.args.flatMap((arg) => {
    if (typeof arg !== 'string') return [arg];
    const bytes = encoder.encode(arg);
    const address = julia.exports.malloc(BigInt(bytes.length));
    new Uint8Array(julia.memory.buffer, Number(address), bytes.length).set(bytes);
    strings.push(address);
    return [address, BigInt(bytes.length)];
  });
  const value = await (julia.async ?? julia.exports)[data.name](...args);
  for (const address of strings) julia.exports.free(address);
  if (!data.read) return { value };
  if (data.read === 'string') {
    const memory = new Uint8Array(julia.memory.buffer);
    const start = Number(value);
    return { value: new TextDecoder().decode(memory.slice(start, memory.indexOf(0, start))) };
  }
  const copy = new globalThis[data.read.array](julia.memory.buffer, Number(value), data.read.length).slice();
  return { value: copy, transfer: [copy.buffer] };
}

/**
 * A Whisk module running on the page's own thread, with the interface of `JuliaWorker`
 * (`ready`, `call`, `post`). Its Julia can call the page's JavaScript functions, the
 * document's included (`options.functions`, see `instantiate`), with nothing between
 * them; while Julia computes, the page waits for it.
 *
 * @param {BufferSource|string|object} wasm  as for `JuliaWorker`
 * @param {object} [options]  those of `JuliaWorker`, and `functions`
 */
export class JuliaPage {
  constructor(wasm, options = {}) {
    this.queue = Promise.resolve();
    const data = { wasm, init: options.init ?? true, files: options.files, snapshot: options.snapshot,
                   environment: options.environment };
    /** Resolves when the Julia runtime has started; rejects if it could not. */
    this.ready = loadModule(data, options.progress ?? (() => {}),
                            { output: options.output, onmessage: options.onmessage, functions: options.functions })
      .then((julia) => { this.julia = julia; return true; });
    // A page that is closed or left for good stops its Julia (`stop` of `instantiate`);
    // one that the browser keeps to come back to (`persisted`) goes on where it was.
    addEventListener('pagehide', (event) => { if (!event.persisted) this.julia?.stop(); });
  }

  /** As `JuliaWorker.call`: calls run one after the other in the order they were made. */
  call(name, args = [], result = undefined) {
    const read = result && (result === 'string' ? result : { array: result.array.name, length: result.length });
    const run = this.queue.then(() => this.ready).then(() => callModule(this.julia, { name, args, read }))
      .then(({ value }) => value);
    this.queue = run.catch(() => {});
    return run;
  }

  /** As `JuliaWorker.post`. */
  post(bytes) {
    this.julia.post(bytes);
  }
}

/**
 * A Whisk module running in a Web Worker, so that the calling thread stays responsive.
 *
 *   const julia = new JuliaWorker(wasmBytes);
 *   const sum = await julia.call('add', [3n, 4n]);
 *   const x = await julia.call('solve', [10n], { array: Float64Array, length: 100 });
 *   const shown = await julia.call('whisk_eval', ['1 + 1'], 'string');
 *
 * Calls run one after the other in the order they were made. Where the engine can
 * suspend wasm calls they are made through `julia.async`, so they may switch Julia
 * tasks and wait for events. For a function driven by continuous input (a slider),
 * `latest` keeps only the newest pending call.
 */
export class JuliaWorker {
  /**
   * @param {BufferSource|string|object} wasm  the module's bytes, the URL to load it
   *        from, or `parts(url)` (the worker then compiles it while it downloads)
   * @param {object} [options]
   * @param {boolean} [options.init]  as for `instantiate`
   * @param {Uint8Array|string|object} [options.files]  a tar archive to unpack into the
   *        module's file system, its URL, or `parts(url)`
   * @param {{memory: string|object, made: string}} [options.snapshot]  where the state
   *        of an already started module is, to continue from (`Whisk.snapshot`): the URL
   *        of its memory or `parts(url)`, and the URL of the list of what its host had
   *        made for it. `wasm` and `files` are then the ones of the snapshot.
   * @param {(received: number, total: number) => void} [options.progress]  told how many
   *        bytes of the files in parts have arrived, and how many there are
   * @param {object} [options.environment]  the module's environment variables
   * @param {(fd: number, text: string) => void} [options.output]  receives what Julia
   *        writes to stdout (1) and stderr (2); by default it goes to the worker's console
   * @param {(message: Uint8Array) => void} [options.onmessage]  receives the messages
   *        the Julia program posts (`WhiskHost.post`)
   */
  constructor(wasm, options = {}) {
    // The worker loads this very file, from wherever it was loaded (a URL or a blob).
    const source = `import { serve } from ${JSON.stringify(import.meta.url)}; serve();`;
    const url = URL.createObjectURL(new Blob([source], { type: 'text/javascript' }));
    this.worker = new Worker(url, { type: 'module' });
    this.pending = new Map();
    this.nextId = 0;
    this.worker.onmessage = ({ data }) => {
      if ('output' in data) {
        options.output(data.output.fd, data.output.text);
        return;
      }
      if ('message' in data) {
        options.onmessage?.(data.message);
        return;
      }
      if ('progress' in data) {
        options.progress?.(data.progress.received, data.progress.total);
        return;
      }
      const { resolve, reject } = this.pending.get(data.id);
      this.pending.delete(data.id);
      if ('error' in data) reject(new Error(data.error));
      else resolve(data.value);
    };
    // the worker runs from a blob and cannot resolve relative URLs itself
    const here = globalThis.location?.href;
    const absolute = (source) =>
      typeof source === 'string' ? new URL(source, here).href :
      typeof source?.parts === 'string' ? parts(new URL(source.parts, here).href) : source;
    /** Resolves when the Julia runtime has started; rejects if it could not. */
    const snapshot = options.snapshot &&
      { memory: absolute(options.snapshot.memory), made: absolute(options.snapshot.made) };
    this.ready = this.request({
      wasm: absolute(wasm), init: options.init ?? true, files: absolute(options.files), snapshot,
      environment: options.environment, forwardOutput: options.output !== undefined,
    });
  }

  request(message) {
    const id = this.nextId++;
    return new Promise((resolve, reject) => {
      this.pending.set(id, { resolve, reject });
      this.worker.postMessage({ id, ...message });
    });
  }

  /**
   * Call the exported Julia function `name`. Julia `Int`s and pointers are BigInt. A
   * string among `args` is passed as two arguments, the address of its UTF-8 bytes and
   * their number (the module must export `malloc` and `free` for that).
   *
   * Without `result` the promise resolves to the function's return value. With
   * `result = { array, length }` the return value is taken as the address of `length`
   * elements of the typed-array class `array`, and the promise resolves to a copy.
   * With `result = 'string'` it is taken as the address of NUL-terminated UTF-8 text.
   */
  call(name, args = [], result = undefined) {
    const read = result && (result === 'string' ? result : { array: result.array.name, length: result.length });
    return this.request({ name, args, read });
  }

  /**
   * Send a message to the Julia program (`WhiskHost.messages`). Unlike a call it does
   * not wait for the program to return from anything: it reaches a program that is
   * running in its event loop.
   */
  post(bytes) {
    this.worker.postMessage({ post: bytes });
  }

  /**
   * A function `(args, onResult, onError)` that calls `name` like `call`, but while a
   * call is running it only remembers the most recent request and drops older ones.
   */
  latest(name, result = undefined) {
    let waiting = null;
    let busy = false;
    const next = () => {
      if (busy || waiting === null) return;
      const { args, onResult, onError } = waiting;
      waiting = null;
      busy = true;
      this.call(name, args, result)
        .then(onResult, onError)
        .finally(() => { busy = false; next(); });
    };
    return (args, onResult, onError = console.error) => {
      waiting = { args, onResult, onError };
      next();
    };
  }

  terminate() {
    this.worker.terminate();
  }
}

/** The worker side of `JuliaWorker`: instantiate the module, then answer calls. */
export function serve() {
  let julia;
  // one call at a time, in the order the requests arrived
  let queue = Promise.resolve();
  const answer = async (data) => {
    if ('wasm' in data) {
      // the page hears about the download at most ten times a second, and at its end
      const report = (received, total) => self.postMessage({ progress: { received, total } });
      const output = data.forwardOutput ? (fd, text) => self.postMessage({ output: { fd, text } }) : undefined;
      const onmessage = (message) => self.postMessage({ message }, [message.buffer]);
      julia = await loadModule(data, report, { output, onmessage });
      return { value: true };
    }
    return callModule(julia, data);
  };
  self.onmessage = ({ data }) => {
    if ('post' in data) {
      // not queued behind the running call: the program it is meant for is that call
      julia.post(data.post);
      return;
    }
    queue = queue.then(async () => {
      try {
        const { value, transfer = [] } = await answer(data);
        self.postMessage({ id: data.id, value }, transfer);
      } catch (error) {
        self.postMessage({ id: data.id, error: String(error?.stack ?? error) });
      }
    });
  };
}
