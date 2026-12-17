import * as monacoApi from './vendor/monaco.js';

// >= 0.55.1: older ones keep disposed diff editors in their registry. 0.57
// moved the worker paths below.
const MONACO_VERSION = "0.55.1";

// Monaco runs tokenizing, diffing and language services in web workers, and
// asks `MonacoEnvironment` for them. Without it every page with an editor
// warned "Could not create web worker(s)" and did that work on the main
// thread. A worker cannot be started from another origin directly, so each one
// is a module worker from a blob that imports Monaco's own worker script, from
// the same version on the same CDN (served as a self-contained module).
const MONACO_WORKERS = {
    json: "language/json/json.worker.js",
    css: "language/css/css.worker.js", scss: "language/css/css.worker.js", less: "language/css/css.worker.js",
    html: "language/html/html.worker.js", handlebars: "language/html/html.worker.js", razor: "language/html/html.worker.js",
    typescript: "language/typescript/ts.worker.js", javascript: "language/typescript/ts.worker.js",
};
if (!self.MonacoEnvironment) {
    self.MonacoEnvironment = {
        getWorker(_moduleId, label) {
            const path = MONACO_WORKERS[label] || "editor/editor.worker.js";
            const url = `https://cdn.jsdelivr.net/npm/monaco-editor@${MONACO_VERSION}/esm/vs/${path}/+esm`;
            const blob = new Blob([`import ${JSON.stringify(url)};`], { type: "text/javascript" });
            return new Worker(URL.createObjectURL(blob), { type: "module", name: label });
        },
    };
}
// Bundle the editor and its lazy language modes in one module graph. Separate
// CDN +esm bundles duplicate Monaco's registry (JSON then registers tokens in
// a registry that does not even know the language).
const monaco = Promise.resolve(monacoApi);

// Monaco's syntax theme is shared by the editors in this window. Follow
// system changes while the book uses automatic colors.
const dark_scheme = window.matchMedia("(prefers-color-scheme: dark)");
function apply_system_theme() {
    const preference = document.documentElement.dataset.bonitobookTheme;
    const dark = preference ? preference === "dark" : dark_scheme.matches;
    monaco.then((m) => m.editor.setTheme(dark ? "vs-dark" : "vs"));
}

function apply_monaco_theme(theme) {
    if (theme === "default") {
        dark_scheme.addEventListener("change", apply_system_theme);
        window.addEventListener("bonitobook-theme-change", apply_system_theme);
        apply_system_theme();
    } else {
        dark_scheme.removeEventListener("change", apply_system_theme);
        window.removeEventListener("bonitobook-theme-change", apply_system_theme);
        monaco.then((m) => m.editor.setTheme(theme));
    }
}

// Monaco's highlighting without an editor: HTML, one `<span>` per line, each
// followed by a `<br/>`, coloured by the current theme's `mtk*` classes. Spaces
// come back as U+00A0 and tabs expanded, so text copied from it is not the
// source; the caller puts the source text back (bonitoagents.js `resource`).
export function colorize(text, language) {
    return monaco.then((m) => m.editor.colorize(text, language, { tabSize: 4 }));
}

// The language Monaco registers for a file name (by extension or exact name),
// "plaintext" if none.
export function language_for_path(path) {
    const name = path.split(/[\\/]/).pop().toLowerCase();
    return monaco.then((m) => {
        for (const lang of m.languages.getLanguages()) {
            if ((lang.filenames || []).some((f) => f.toLowerCase() === name)) return lang.id;
            if ((lang.extensions || []).some((e) => name.endsWith(e.toLowerCase()))) return lang.id;
        }
        return "plaintext";
    });
}

const HTML_TO_IMAGE = "https://cdnjs.cloudflare.com/ajax/libs/html-to-image/1.10.10/html-to-image.min.js";
let htmlToImagePromise = null;

function get_html_to_image() {
    if (typeof htmlToImage !== "undefined") {
        return Promise.resolve(htmlToImage);
    }
    if (!htmlToImagePromise) {
        htmlToImagePromise = new Promise((resolve, reject) => {
            const existing = document.querySelector('script[data-bonitobook-html-to-image="1"]');
            if (existing) {
                existing.addEventListener("load", () => resolve(htmlToImage));
                existing.addEventListener("error", reject);
                return;
            }
            const script = document.createElement("script");
            script.src = HTML_TO_IMAGE;
            script.async = true;
            script.dataset.bonitobookHtmlToImage = "1";
            script.onload = () => resolve(htmlToImage);
            script.onerror = (error) => {
                script.remove();
                htmlToImagePromise = null;
                reject(error);
            };
            document.head.appendChild(script);
        });
    }
    return htmlToImagePromise;
}

// Configure Julia language support with auto-indentation
monaco.then((m) => {
    m.languages.setLanguageConfiguration('julia', {
        brackets: [
            ['(', ')'],
            ['[', ']'],
            ['{', '}']
        ],
        autoClosingPairs: [
            { open: '(', close: ')' },
            { open: '[', close: ']' },
            { open: '{', close: '}' },
            { open: '"', close: '"' },
            { open: "'", close: "'" }
        ],
        surroundingPairs: [
            { open: '(', close: ')' },
            { open: '[', close: ']' },
            { open: '{', close: '}' },
            { open: '"', close: '"' },
            { open: "'", close: "'" }
        ],
        indentationRules: {
            increaseIndentPattern: /^(\s*|.*=\s*|.*@\w*\s*)[\w\s]*(?:["'`][^"'`]*["'`])*[\w\s]*\b(if|while|for|function|macro|(mutable\s+)?struct|abstract\s+type|primitive\s+type|let|quote|try|begin|.*\)\s*do|else|elseif|catch|finally)\b(?!(?:.*\bend\b(\s*|\s*#.*$)|(?:[^\[\]]*\].*)).*)$/,
            decreaseIndentPattern: /^\s*(end|else|elseif|catch|finally)\b.*$/
        },
        onEnterRules: [
            {
                beforeText: /^\s*(begin|for|if|while|function|macro|let|try|struct|mutable\s+struct|abstract\s+type|primitive\s+type|module|baremodule|quote|do)\b.*$/,
                action: { indentAction: m.languages.IndentAction.Indent }
            },
            {
                beforeText: /^\s*(end|else|elseif|catch|finally)\b.*$/,
                action: { indentAction: m.languages.IndentAction.Outdent }
            }
        ]
    });
});

// A wheel is the editor's only while it can scroll that way. Otherwise Monaco
// must not see it (it cancels every wheel) and the browser scrolls the page.
// Capture phase, so this runs first. `editor_at(e)` is the editor under the
// wheel; `owner` the wrapper, whose disposed editor takes no wheel at all.
function pass_wheel_unless_scrollable(container, editor_at, owner) {
    container.addEventListener("wheel", (e) => {
        if (owner.disposed) return;
        const editor = editor_at(e);
        const layout = editor.getLayoutInfo();
        const sideways = Math.abs(e.deltaX) > Math.abs(e.deltaY);
        const pos = sideways ? editor.getScrollLeft() : editor.getScrollTop();
        const max = sideways ? editor.getScrollWidth() - layout.contentWidth
                             : editor.getScrollHeight() - layout.height;
        const delta = sideways ? e.deltaX : e.deltaY;
        const can_scroll = delta < 0 ? pos > 0 : (delta > 0 && pos < max - 1);
        if (!can_scroll) e.stopPropagation();
    }, { capture: true, passive: true });
}

// Monaco's one hover-delegate factory is bound by the last constructed code
// editor. A diff's inner editors bind it to the diff's scoped service, so
// disposing that diff breaks every later hover and suggest widget ("Instantiation
// Service has been disposed"). A throwaway plain editor binds it to the global
// service, once until the next diff is created. Still needed in 0.57.
let hover_factory_global = true;
function rebind_hover_factory(m) {
    if (hover_factory_global) return;
    m.editor.create(document.createElement("div")).dispose();
    hover_factory_global = true;
}

// Function to check if we're in export mode
function is_export_mode() {
    return window.BONITO_EXPORT_MODE === true;
}

// A finger instead of a mouse: a drag scrolls the page, a tap selects, and
// nothing reacts to hovering. Asked every time, since a tablet can gain a mouse.
const COARSE_POINTER = window.matchMedia("(pointer: coarse)");
const NARROW_SCREEN = window.matchMedia("(max-width: 640px)");
export function is_touch() {
    return COARSE_POINTER.matches;
}

// What an editor is created with on a narrow screen, where the width goes to
// the code: a cell's has no line numbers and no gutter, a file's slim ones and
// no minimap.
function narrow_options(options, in_cell) {
    return in_cell
        ? { ...options, lineNumbers: "off", lineDecorationsWidth: 10, glyphMargin: false, folding: false }
        : { ...options, lineNumbersMinChars: 3, glyphMargin: false, folding: false, minimap: { enabled: false } };
}

export class MonacoEditor {
    constructor(
        editor_div,
        options,
        init_callback,
        hiding_direction,
        visible,
        theme,
        font_size = null
    ) {
        this.editor_div = editor_div;
        this.options = options;
        this.initialized = false;
        this.hiding_direction = hiding_direction;
        this.theme = theme.value;
        this.monaco = monaco;
        this.disposed = false;
        this.theme_obs = theme;
        this.on_theme = (new_theme) => this.set_theme(new_theme);
        theme.on(this.on_theme);
        this.font_size = options.fontSize == null ? font_size : null;
        this.on_font_size = (fontSize) => {
            if (this.initialized) this.update_options({ fontSize });
        };
        this.font_size?.on(this.on_font_size);
        this.editor = new Promise((resolve) => {
            this.resolve_setup = resolve;
        });
        if (visible) {
            this.initialize();
        }
        init_callback(this);
    }
    set_theme(theme) {
        this.theme = theme;
        apply_monaco_theme(theme);
    }
    update_options(options) {
        this.editor.then((x) => x.updateOptions(options));
    }
    initialize() {
        // Once: a toggle may call this from both its transition and its timer.
        if (this.initializing) return;
        this.initializing = true;
        monaco.then((monaco) => {
            if (this.disposed) return;      // its session ended before it was shown
            const div = this.editor_div;
            const in_cell = !div.classList.contains("file-editor");
            const options = NARROW_SCREEN.matches ? narrow_options(this.options, in_cell) : this.options;
            const fontSize = this.font_size?.value;
            const editor = monaco.editor.create(div, fontSize == null ? options : { ...options, fontSize });
            div._editor_instance = this.editor;
            this.set_theme(this.theme);
            this.initialized = true;

            pass_wheel_unless_scrollable(div, () => editor, this);

            this.resolve_setup(editor);
        });
    }
    // Monaco keeps editors and their models until disposed. The event tells a
    // host holding this node out of the document (a virtual list) that the
    // content is dead. The container keeps its size.
    dispose() {
        if (this.disposed) return;
        this.disposed = true;
        this.theme_obs.off(this.on_theme);
        this.font_size?.off(this.on_font_size);
        this.editor_div.dispatchEvent(new CustomEvent("monaco-editor-disposed", { bubbles: true }));
        if (this.initialized) this.editor.then((editor) => editor.dispose());   // and its model
    }
    toggle_editor(show) {
        const div = this.editor_div;
        toggle_elem(show, div, this.hiding_direction);
        if (show && !this.initialized) {
            // if just toggled visibility, we need to wait for the transition to end
            // to have the width/height on the final value
            const callback = () => {
                this.initialize();
                // Remove listener to prevent multiple calls
                div.removeEventListener("transitionend", callback);
            };
            const transition_str = getComputedStyle(div).transitionDuration;
            const transition = parseFloat(transition_str) * 1000;
            if (transition === 0) {
                callback();
            } else {
                div.addEventListener("transitionend", callback);
                setTimeout(callback, transition);
            }
        }
    }
}

export class EvalEditor {
    constructor(
        monaco_editor,
        output_div,
        logging_div,
        direction,
        js_to_julia,
        julia_to_js,
        source_obs,
        show_output,
        show_logging,
        do_resize_to_lines = true
    ) {
        this.message_queue = [];
        this.editor = monaco_editor;
        this.output_div = output_div;
        this.logging_div = logging_div;
        this.direction = direction;
        this.source_obs = source_obs;

        this.show_output = show_output;
        this.show_logging = show_logging;

        this.js_to_julia = js_to_julia;
        julia_to_js.on((message) => {
            this.process_message(message);
        });
        monaco.then((monaco) => {
            monaco_editor.editor.then((editor) => {
                if (do_resize_to_lines) {
                    resize_to_lines(editor, monaco, this.editor.editor_div);
                }
                editor.addCommand(
                    monaco.KeyMod.CtrlCmd | monaco.KeyCode.KeyP, // Ctrl+P or Cmd+P
                    () => {
                        // Trigger the built-in command palette command
                        editor.trigger(
                            "keyboard",
                            "editor.action.quickCommand",
                            null
                        );
                    }
                );
                add_command(
                    editor,
                    "Eval cell",
                    [monaco.KeyMod.CtrlCmd | monaco.KeyCode.Enter],
                    () => {
                        this.set_source(editor);
                        this.run();
                        this.send();
                    }
                );
                add_command(
                    editor,
                    "Eval cell + add new cell",
                    [monaco.KeyMod.Shift | monaco.KeyCode.Enter],
                    () => {
                        this.set_source(editor);
                        this.run();
                        this.send();
                        move_down(editor);
                    }
                );
                add_command(
                    editor,
                    "Save",
                    [monaco.KeyMod.CtrlCmd | monaco.KeyCode.KeyS],
                    () => {
                        this.set_source(editor);
                        this.send();
                    }
                );
            });
        });
    }
    run() {
        this.message_queue.push({ type: "run" });
    }
    set_source(editor) {
        this.message_queue.push({
            type: "new-source",
            data: editor.getValue(),
        });
    }
    send() {
        if (this.message_queue.length === 0) return;
        if (this.message_queue.length === 1) {
            this.js_to_julia.notify(this.message_queue[0]);
        } else {
            console.log(this.message_queue);
            this.js_to_julia.notify({
                type: "multi",
                data: this.message_queue,
            });
        }
        this.message_queue = [];
    }
    process_message(message) {
        if (message.type === "get-source") {
            this.editor.editor.then((editor) => {
                this.js_to_julia.notify({
                    type: "new-source",
                    data: editor.getValue(),
                });
            });
        } else if (message.type === "set-source") {
            this.editor.editor.then((editor) => {
                editor.setValue(message.data);
            });
        } else if (message.type === "run-from-newest") {
            if (!this.editor.initializing) {
                this.run();
                this.send();
                return;
            }
            this.editor.editor.then((editor) => {
                const newest_source = editor.getValue();
                if (this.source_obs.value != newest_source) {
                    this.message_queue.push({
                        type: "new-source",
                        data: newest_source,
                    });
                }
                this.run();
                this.send();
            });
        } else if (message.type === "toggle-editor") {
            this.editor.toggle_editor(message.data);
        } else if (message.type === "toggle-output") {
            this.show_output = message.data;
            toggle_elem(message.data, this.output_div, this.direction);
        } else if (message.type === "toggle-logging") {
            this.show_logging = message.data;
            toggle_elem(message.data, this.logging_div, this.direction);
        } else if (message.type === "capture-output") {
            this.capture_output(message.format || "png", message.request_id);
        } else if (message.type === "goto-line") {
            this.editor.editor.then((editor) => {
                const lineNumber = Math.max(1, message.line);
                const model = editor.getModel();
                const totalLines = model.getLineCount();

                // Ensure line number is within bounds
                const targetLine = Math.max(1, Math.min(lineNumber, totalLines));

                // Set cursor position and reveal line
                editor.setPosition({
                    lineNumber: targetLine,
                    column: 1
                });
                editor.revealLineInCenter(targetLine);
                editor.focus();
            });
        } else if (message.type === "multi") {
            message.data.forEach(this.process_message.bind(this));
        } else {
            console.warn("Unknown message type:", message.type);
        }
    }
    async capture_output(format, request_id) {
        try {
            const lib = await get_html_to_image();
            const node = this.output_div;
            if (!node) {
                this.js_to_julia.notify({
                    type: "captured-output",
                    ok: false,
                    request_id,
                    error: "No output node found"
                });
                return;
            }
            const hidden_h = node.classList.contains("hide-horizontal");
            const hidden_v = node.classList.contains("hide-vertical");
            if (hidden_h) node.classList.remove("hide-horizontal");
            if (hidden_v) node.classList.remove("hide-vertical");

            const filter = (domNode) => domNode.tagName !== "SCRIPT";
            let data_url;
            try {
                // WGLMakie mounts the canvas before its first draw. Its loading
                // indicator is removed when the figure is ready to copy.
                const deadline = performance.now() + 3000;
                while (node.querySelector(".wglmakie-spinner")) {
                    if (performance.now() > deadline) {
                        throw new Error("The WGLMakie figure did not finish drawing");
                    }
                    await new Promise((resolve) => setTimeout(resolve, 25));
                }
                await new Promise((r) => requestAnimationFrame(() => r()));
                if (format === "svg") {
                    data_url = await lib.toSvg(node, { filter, cacheBust: true });
                } else {
                    data_url = await lib.toPng(node, { filter, cacheBust: true, pixelRatio: 2 });
                }
            } finally {
                if (hidden_h) node.classList.add("hide-horizontal");
                if (hidden_v) node.classList.add("hide-vertical");
            }

            this.js_to_julia.notify({
                type: "captured-output",
                ok: true,
                request_id,
                format: format === "svg" ? "svg" : "png",
                data_url
            });
        } catch (e) {
            this.js_to_julia.notify({
                type: "captured-output",
                ok: false,
                request_id,
                error: String(e)
            });
        }
    }
    toggle_editor(show) {
        this.editor.toggle_editor(show);
        this.js_to_julia.notify({
            type: "toggle-editor",
            data: show,
        });
    }
    toggle_output(show) {
        this.show_output = show;
        this.js_to_julia.notify({
            type: "toggle-output",
            data: show,
        });
        toggle_elem(show, this.output_div, this.direction);
    }
    toggle_logging(show) {
        this.show_logging = show;
        this.js_to_julia.notify({
            type: "toggle-logging",
            data: show,
        });
        toggle_elem(show, this.logging_div, this.direction);
    }
}

class Book {
    constructor() {
        this.cells = []; // Ordered list of cell uuids
        this.editors = {}; // Map of editors by id
    }

    update_order(uuids) {
        this.cells = uuids;
    }

    reorder_cells(uuids) {
        const container = document.querySelector(".book-cells");
        let next = null;
        for (let i = uuids.length - 1; i >= 0; i--) {
            const item = this.get_cell_item(uuids[i]);
            if (!item || item.parentElement !== container) continue;
            if (item.nextElementSibling !== next) window.Bonito.Sessions.move_dom_node(item, container, next);
            next = item;
        }
        this.update_order(uuids);
    }

    add_editor(editor, uuid) {
        this.editors[uuid] = editor;
    }

    add_below(uuid_above, uuid) {
        const index = this.cells.indexOf(uuid_above);
        if (index === -1) {
            throw new Error("Cell not found in the book.");
        }
        this.cells.splice(index + 1, 0, uuid);
    }

    get_up(editor) {
        const uuid = editor.cell_uuid;
        const index = this.cells.indexOf(uuid);
        if (index <= 0) return null;
        for (let i = index - 1; i >= 0; i--) {
            // skip hidden cells
            const up_uuid = this.cells[i];
            if (this.editors[up_uuid]) {
                return this.editors[up_uuid];
            }
        }
        return null;
    }

    get_down(editor) {
        const uuid = editor.cell_uuid;
        const index = this.cells.indexOf(uuid);
        if (index === -1 || index >= this.cells.length - 1) return null;
        for (let i = index + 1; i < this.cells.length; i++) {
            // skip hidden cells
            const down_uuid = this.cells[i];
            if (this.editors[down_uuid]) {
                return this.editors[down_uuid];
            }
        }
        return null;
    }
    remove_editor(uuid) {
        delete this.editors[uuid];
        const index = this.cells.indexOf(uuid);
        if (index !== -1) {
            this.cells.splice(index, 1);
        }
        this.get_cell_item(uuid)?.remove();
    }

    setup_drag_drop(move_cell_obs) {
        this.move_cell_obs = move_cell_obs;
        this.drag_state = null;
        this.drop_indicator = null;
        this.scroll_parent = document.querySelector(".book-cells-area");
        this.auto_scroll_speed = 0;
        this.scroll_interval = null;

        // Ensure we only add listeners once globally
        if (window._BONITO_DRAG_LISTENERS_SET) return;
        window._BONITO_DRAG_LISTENERS_SET = true;

        // Use document-level listeners to handle dragging over sticky menus and off-screen
        document.addEventListener("dragover", (e) => {
            if (this.drag_state) this.handle_drag_over(e);
        });
        document.addEventListener("drop", (e) => {
            if (this.drag_state) this.handle_drop(e);
        });
        document.addEventListener("dragenter", (e) => {
            if (this.drag_state) e.preventDefault();
        });
    }

    start_auto_scroll(speed) {
        this.auto_scroll_speed = speed;
        if (!this.scroll_interval) {
            this.scroll_interval = setInterval(() => {
                if (this.scroll_parent && this.auto_scroll_speed !== 0) {
                    this.scroll_parent.scrollTop += this.auto_scroll_speed;
                }
            }, 16); // ~60fps
        }
    }

    stop_auto_scroll() {
        if (this.scroll_interval) {
            clearInterval(this.scroll_interval);
            this.scroll_interval = null;
        }
        this.auto_scroll_speed = 0;
    }

    get_cell_wrapper(uuid) {
        const el = document.getElementById(uuid);
        return el ? el.parentElement : null;
    }

    get_cell_item(uuid) {
        const wrapper = this.get_cell_wrapper(uuid);
        // A cell added after mounting has its own Bonito session fragment.
        return wrapper?.closest("[data-book-cell]") ?? wrapper;
    }

    start_drag(uuid, event) {
        const wrapper = this.get_cell_wrapper(uuid);
        if (!wrapper) return;
        this.drag_state = { uuid, wrapper };
        this.drag_start_y = event.clientY; // Track starting position
        wrapper.classList.add("dragging");

        // Create drop indicator line
        if (!this.drop_indicator) {
            this.drop_indicator = document.createElement("div");
            this.drop_indicator.className = "drop-indicator";
        }

        // Use a custom data type to prevent browser from navigating if dropped on URL bar
        event.dataTransfer.effectAllowed = "move";
        event.dataTransfer.setData("application/x-bonitobook-cell", String(uuid));
        
        // Use a transparent drag image to avoid the "ghost" text follow
        const img = new Image();
        img.src = 'data:image/gif;base64,R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7';
        event.dataTransfer.setDragImage(img, 0, 0);
    }

    end_drag() {
        this.stop_auto_scroll();
        if (this.drag_state) {
            this.drag_state.wrapper.classList.remove("dragging");
            this.drag_state = null;
        }
        if (this.drop_indicator && this.drop_indicator.parentElement) {
            this.drop_indicator.remove();
        }
        // Clear all drop target highlights
        document.querySelectorAll(".drop-target-before, .drop-target-after").forEach(el => {
            el.classList.remove("drop-target-before", "drop-target-after");
        });
    }

    handle_drag_over(event) {
        if (!this.drag_state) return;
        event.preventDefault(); // Always prevent default to allow drop
        event.dataTransfer.dropEffect = "move";

        // Find scroll parent if missing or detached
        if (!this.scroll_parent || !this.scroll_parent.isConnected) {
            this.scroll_parent = document.querySelector(".book-cells-area");
        }

        // Handle auto-scrolling
        if (this.scroll_parent) {
            // Use viewport-relative boundaries for perfect symmetry and menu handling
            const threshold = 180;
            const topDist = event.clientY; // relative to viewport top
            const bottomDist = window.innerHeight - event.clientY; // relative to viewport bottom

            // Directional lock: only scroll if moving towards edge or already at extreme edge
            const movedTop = event.clientY < this.drag_start_y - 5 || event.clientY < 40;
            const movedBottom = event.clientY > this.drag_start_y + 5 || (window.innerHeight - event.clientY) < 40;

            // Symmetry check: use the same formula for both directions
            const calculateSpeed = (dist) => {
                if (dist >= threshold) return 0;
                // intensity: 0 at threshold, 1 at edge
                const intensity = (threshold - dist) / threshold;
                // Quadratic ramp (0 to ~12px per frame)
                return Math.pow(Math.min(1.1, intensity), 2) * 12.0;
            };

            const sTop = calculateSpeed(topDist);
            const sBottom = calculateSpeed(bottomDist);

            if (sTop > 0 && movedTop) {
                this.start_auto_scroll(-sTop);
            } else if (sBottom > 0 && movedBottom) {
                this.start_auto_scroll(sBottom);
            } else {
                this.stop_auto_scroll();
            }
        }

        // Find closest cell wrapper
        const target = this.find_closest_cell(event.clientY);
        if (!target) return;

        const rect = target.wrapper.getBoundingClientRect();
        const midY = rect.top + rect.height / 2;
        const before = event.clientY < midY;

        // Visual feedback: drop indicator and highlights
        if (before) {
            target.wrapper.insertAdjacentElement("beforebegin", this.drop_indicator);
            target.wrapper.classList.add("drop-target-before");
            target.wrapper.classList.remove("drop-target-after");
        } else {
            target.wrapper.insertAdjacentElement("afterend", this.drop_indicator);
            target.wrapper.classList.add("drop-target-after");
            target.wrapper.classList.remove("drop-target-before");
        }

        // Remove highlights from other cells
        for (const uuid of this.cells) {
            if (uuid === target.uuid) continue;
            const wrapper = this.get_cell_wrapper(uuid);
            if (wrapper) {
                wrapper.classList.remove("drop-target-before", "drop-target-after");
            }
        }

        this.drop_indicator.dataset.targetUuid = String(target.uuid);
        this.drop_indicator.dataset.before = String(before);
    }

    handle_drop(event) {
        event.preventDefault();
        if (!this.drag_state || !this.drop_indicator) return;

        const from_uuid = this.drag_state.uuid;
        const target_uuid = parseInt(this.drop_indicator.dataset.targetUuid);
        const before = this.drop_indicator.dataset.before === "true";

        if (isNaN(target_uuid) || from_uuid === target_uuid) {
            this.end_drag();
            return;
        }

        // Calculate new 1-based index for Julia
        let target_idx = this.cells.indexOf(target_uuid);
        if (target_idx === -1) { this.end_drag(); return; }

        // Adjust for before/after
        if (!before) target_idx += 1;
        // Convert to 1-based
        const to_index = target_idx + 1;

        // Reorder in JS cells array
        const from_idx = this.cells.indexOf(from_uuid);
        this.cells.splice(from_idx, 1);
        const adjusted = from_idx < target_idx ? target_idx - 1 : target_idx;
        this.cells.splice(adjusted, 0, from_uuid);

        // Reorder in DOM
        const wrapper = this.get_cell_item(from_uuid);
        const target_wrapper = this.get_cell_item(target_uuid);
        if (wrapper && target_wrapper) {
            const ref = before ? target_wrapper : target_wrapper.nextSibling;
            window.Bonito.Sessions.move_dom_node(wrapper, target_wrapper.parentElement, ref);
        }

        // Notify Julia
        this.move_cell_obs.notify({ uuid: from_uuid, to_index: to_index });
        this.end_drag();
    }

    find_closest_cell(clientY) {
        let closest = null;
        let closestDist = Infinity;
        for (const uuid of this.cells) {
            if (this.drag_state && uuid === this.drag_state.uuid) continue;
            const wrapper = this.get_cell_wrapper(uuid);
            if (!wrapper) continue;
            const rect = wrapper.getBoundingClientRect();
            const mid = rect.top + rect.height / 2;
            const dist = Math.abs(clientY - mid);
            if (dist < closestDist) {
                closestDist = dist;
                closest = { uuid, wrapper };
            }
        }
        return closest;
    }
}

export const BOOK = new Book();

/**
 * Insert editor at a specific index (1-based)
 * @param {HTMLElement} elem - The editor element to insert
 * @param {number} uuid - The unique ID for the editor
 * @param {number} index - The 1-based index where to insert (1 = beginning)
 */
export function insert_editor_at_index(elem, uuid, index) {
    elem.dataset.bookCell = String(uuid);
    const arrayIndex = Math.min(index - 1, BOOK.cells.length);
    const next = BOOK.get_cell_item(BOOK.cells[arrayIndex]);
    const last = BOOK.get_cell_item(BOOK.cells.at(-1));
    if (next) {
        next.before(elem);
    } else if (last) {
        last.after(elem);
    } else {
        document.querySelector(".book-cells")?.append(elem);
    }
    BOOK.cells.splice(arrayIndex, 0, uuid);
}

// Backwards compatibility wrappers
export function add_editor_at_beginning(elem, uuid) {
    insert_editor_at_index(elem, uuid, 1);
}

export function add_editor_below(above_editor_uuid, elem, uuid) {
    const idx = BOOK.cells.indexOf(above_editor_uuid);
    if (idx !== -1) {
        insert_editor_at_index(elem, uuid, idx + 2); // +1 for 0->1 based, +1 for after
    }
}

export function add_command(editor, label, keybinding, callback) {
    editor.addAction({
        // An unique identifier of the contributed action.
        id: label,
        // A label of the action that will be presented to the user.
        label: label,
        // An optional array of keybindings for the action.
        keybindings: keybinding,
        contextMenuGroupId: "navigation",
        contextMenuOrder: 1.5,
        // Method that will be executed when the action is triggered.
        // @param editor The editor instance is passed in as a convenience
        run: callback,
    });
}

export function resize_to_lines(editor, monaco, editor_div, retryCount = 0) {
    // Check if editor and required methods exist
    // Resize editor based on content
    let ignoreEvent = false;
    const update_height = () => {
        const contentHeight = editor.getContentHeight();
        editor_div.style.height = `${contentHeight}px`;
        try {
            ignoreEvent = true;
            // Get the current width of the editor div to maintain it
            const currentWidth = editor_div.offsetWidth;
            editor.layout({ width: currentWidth, height: contentHeight });
        } finally {
            ignoreEvent = false;
        }
    };
    editor.onDidContentSizeChange(update_height);
    update_height();
}

export function toggle_elem(show, elem, direction) {
    const hide_class = `hide-${direction}`;
    const show_class = `show-${direction}`;
    if (!elem) {
        console.warn("No element to toggle");
        return;
    }
    if (show) {
        elem.classList.remove(hide_class);
    } else {
        elem.classList.add(hide_class);
    }
}

// The outline lists the headings of the text cells. It is read from the page
// each time it opens, so it never lags behind the cells. A click on a heading
// scrolls to it; a click next to the list or Escape closes it.
export function setup_outline(button, panel, list) {
    const close = () => panel.classList.remove("open");
    const open = () => {
        const headings = document.querySelectorAll(".book-cells .cell-output-markdown :is(h1, h2, h3)");
        const items = Array.from(headings, (heading) => {
            const item = document.createElement("button");
            item.type = "button";
            item.className = `book-outline-item level-${heading.tagName[1]}`;
            item.textContent = heading.textContent;
            item.addEventListener("click", () => {
                close();
                heading.scrollIntoView({ behavior: "smooth", block: "start" });
            });
            return item;
        });
        if (items.length === 0) {
            const empty = document.createElement("div");
            empty.className = "book-outline-empty";
            empty.textContent = "The headings of the text cells are listed here.";
            items.push(empty);
        }
        list.replaceChildren(...items);
        panel.classList.add("open");
    };
    button.addEventListener("click", () => (panel.classList.contains("open") ? close() : open()));
    panel.addEventListener("click", (e) => {
        if (e.target === panel) close();
    });
    document.addEventListener("keydown", (e) => {
        if (e.key === "Escape") close();
    });
}

// One cell is selected at a time: the one that was last clicked or tapped.
function select_cell(cell) {
    document.querySelectorAll(".bb-cell.bb-selected").forEach((other) => {
        if (other !== cell) other.classList.remove("bb-selected");
    });
    if (cell) cell.classList.add("bb-selected");
}

// An on-screen keyboard covers the lower part of the page without resizing it.
// `--keyboard-inset` is how much it covers, so that what is fixed to the bottom
// of the screen (the buttons of the selected cell) can stay above it.
function track_keyboard() {
    const viewport = window.visualViewport;
    if (!viewport) return;
    const update = () => {
        const inset = Math.max(0, window.innerHeight - viewport.height - viewport.offsetTop);
        document.documentElement.style.setProperty("--keyboard-inset", `${Math.round(inset)}px`);
    };
    viewport.addEventListener("resize", update);
    viewport.addEventListener("scroll", update);
    update();
}

// A click outside of every cell selects none. On a touch screen it also ends
// editing: not every browser takes the focus from a text field when the page
// behind it is tapped, and the keyboard would stay.
let outside_clicks_watched = false;
function watch_outside_clicks() {
    if (outside_clicks_watched) return;
    outside_clicks_watched = true;
    track_keyboard();
    document.addEventListener("click", (e) => {
        activate_plot(e.target.closest(".cell-output canvas"));
        if (e.target.closest(".bb-cell, .new-cell-menu")) return;
        select_cell(null);
        const active = document.activeElement;
        if (is_touch() && active && active.closest(".bb-cell")) active.blur();
    });
}

// A plot that is turned by dragging (a 3D scene with orbit controls) claims
// every touch on it, and a finger that lands on it could no longer scroll the
// page. On a touch screen such a plot therefore lets vertical drags scroll (see
// `.cell-output canvas` in the style) until it is tapped: then it is active
// and takes all touches, until something else is tapped.
function activate_plot(canvas) {
    document.querySelectorAll(".cell-output canvas.bb-active").forEach((other) => {
        if (other !== canvas) other.classList.remove("bb-active");
    });
    // the inline style is how the plot says that it handles touches itself
    if (canvas && is_touch() && canvas.style.touchAction === "none") canvas.classList.add("bb-active");
}

export function setup_cell_editor(
    eval_editor,
    buttons_id,
    container_id,
    card_content_id,
    loading_obs,
    all_visible_obs,
    // Markdown unhiding behavior
    hide_on_focus_obs,
    focused,
) {
    const buttons = document.getElementById(buttons_id);
    const container = document.getElementById(container_id);
    const card_content = document.getElementById(card_content_id);

    watch_outside_clicks();
    eval_editor.focused = focused;
    // The state of the cell is kept as classes of its container (`.bb-cell`):
    // the class of the element around it is rewritten when the cell collapses.
    const cell = container;

    // The cell's buttons show while the mouse is over the cell, and for the
    // selected cell: on a touch screen there is no hovering, and a tap selects.
    // Hidden, they take no clicks (see `.hover-buttons` in the style).
    if (!is_export_mode()) {
        container.addEventListener("mouseover", () => cell.classList.add("bb-hover"));
        container.addEventListener("mouseout", () => cell.classList.remove("bb-hover"));
        container.addEventListener("click", () => select_cell(cell));
    }

    // Monaco takes every touch it gets, so a finger dragged over code would
    // scroll nothing. On a touch screen the editor of a cell therefore takes
    // touches only while the cell is edited: a tap on the code starts that, and
    // it ends when the editor loses the focus.
    const editor_div = eval_editor.editor.editor_div;
    const lock = () => editor_div.classList.toggle("bb-locked", is_touch());
    lock();
    // a tablet can gain or lose a mouse
    COARSE_POINTER.addEventListener("change", lock);
    editor_div.addEventListener("click", (e) => {
        if (!editor_div.classList.contains("bb-locked")) return;
        editor_div.classList.remove("bb-locked");
        eval_editor.editor.editor.then((editor) => {
            const target = editor.getTargetAtClientPoint(e.clientX, e.clientY);
            if (target && target.position) editor.setPosition(target.position);
            editor.focus();
        });
    });

    // Track focus events on the Monaco editor
    eval_editor.editor.editor.then((editor) => {
        editor.onDidBlurEditorWidget(lock);
        editor.onDidFocusEditorWidget(() => {
            // Clear focus from all other cells first
            Object.entries(BOOK.editors).forEach(([uuid, other]) => {
                if (other !== editor) {
                    other.focused.notify(false);
                }
            });
            // Set this cell as focused
            focused.notify(true);
        });
    });
    // Track loading state with minimum 1 second visibility
    focused.on((x) => {
        if (x) {
            card_content.classList.add("focused");
        } else {
            card_content.classList.remove("focused");
        }
    });

    let loadingTimeout = null;
    let loadingStartTime = null;

    loading_obs.on((x) => {
        if (x) {
            // Starting to load
            card_content.classList.add("loading-cell");
            loadingStartTime = Date.now();
            // Clear any existing timeout
            if (loadingTimeout) {
                clearTimeout(loadingTimeout);
                loadingTimeout = null;
            }
        } else {
            // Loading finished
            const currentTime = Date.now();
            const elapsedTime = currentTime - (loadingStartTime || currentTime);
            const remainingTime = Math.max(0, 1000 - elapsedTime); // Ensure at least 1000ms

            if (remainingTime > 0) {
                // Wait for the remaining time before removing the class
                loadingTimeout = setTimeout(() => {
                    card_content.classList.remove("loading-cell");
                    loadingTimeout = null;
                }, remainingTime);
            } else {
                // Already been 1 second or more, remove immediately
                card_content.classList.remove("loading-cell");
            }
        }
    });
    all_visible_obs.on((x) => {
        toggle_elem(x, card_content, "vertical");
    });
    // Only add markdown click-to-edit behavior if not in export mode
    if (!is_export_mode()) {
        // With a mouse, a click on the text of a markdown cell edits it. A finger
        // touches text all the time, to scroll or to select the cell, so there
        // the cell's "code" button is the way in.
        container.addEventListener("focus", (e) => {
            if (hide_on_focus_obs.value && !is_touch()) {
                eval_editor.toggle_editor(true);
                eval_editor.toggle_output(false);
            }
        });
        container.addEventListener("click", (e) => {
            if (hide_on_focus_obs.value && !is_touch()) {
                // Only trigger if click is on output area, not on the Monaco editor
                const monacoEditor = container.querySelector(".monaco-editor");
                if (!monacoEditor || !monacoEditor.contains(e.target)) {
                    eval_editor.toggle_editor(true);
                    eval_editor.toggle_output(false);
                    // Request current source from Julia to ensure editor has the right content
                    eval_editor.js_to_julia.notify({
                        type: "get-source",
                    });
                    // Focus the editor once it's ready
                    eval_editor.editor.editor.then((editor) => {
                        editor.focus();
                    });
                }
            }
        });
        // Leaving a text cell whose source is open renders it again. A cell that
        // was only selected has nothing to render, and its editor may not exist
        // yet: waiting for it here would close the source the moment it is
        // opened later.
        container.addEventListener("focusout", (e) => {
            if (!hide_on_focus_obs.value || container.contains(e.relatedTarget)) return;
            const source = eval_editor.editor;
            if (!source.initialized || source.editor_div.classList.contains(`hide-${source.hiding_direction}`)) return;
            source.editor.then((editor) => {
                eval_editor.toggle_editor(false);
                eval_editor.toggle_output(true);
                eval_editor.set_source(editor);
                eval_editor.run();
                eval_editor.send();
            });
        });
    }

    // Drag & drop: wire up drag handle and cell wrapper
    const drag_handle = buttons.querySelector(".drag-handle");
    if (drag_handle) {
        // The cell wrapper is the outermost parent with the cell id
        const cell_div = container.closest("[id]");
        const cell_wrapper = cell_div ? cell_div.parentElement : null;
        const uuid = cell_div ? parseInt(cell_div.id) : null;
        if (cell_wrapper && uuid !== null) {
            drag_handle.addEventListener("dragstart", (e) => {
                BOOK.start_drag(uuid, e);
            });
            drag_handle.addEventListener("dragend", () => {
                BOOK.end_drag();
            });
        }
    }
}


class Connection {
    constructor(inbox, outbox) {
        this.inbox = inbox;
        this.outbox = outbox;
        this.message_id = 0;
        this.promises = {};

        this.on_response = (msg) => {
            const [id, data] = msg;
            const promise = this.promises[id];
            if (promise) {
                delete this.promises[id];
                promise.resolve(data);
            }
        };
        inbox.on(this.on_response);
    }

    send(data) {
        const id = crypto.randomUUID();
        return new Promise((resolve) => {
            this.promises[id] = { resolve };
            this.outbox.notify([id, data]);
        });
    }

    dispose() {
        this.inbox.off(this.on_response);
        for (const { resolve } of Object.values(this.promises)) resolve([]);
        this.promises = {};
    }
}

export async function register_completions(symbols_url, inbox, outbox) {
    const comm = inbox == null ? null : new Connection(inbox, outbox);
    const m = await monaco;
    let symbols;
    const provider = m.languages.registerCompletionItemProvider("julia", {
        triggerCharacters: comm ? [".", "/", ":", "@", "(", "[", '"', "\\"] : ["\\"],
        async provideCompletionItems(model, position, context, token) {
            const { lineNumber: line, column } = position;
            const text = model.getLineContent(line).slice(0, column - 1);
            const prefix = text.match(/\\[^\s\\]*$/)?.[0];
            if (prefix) {
                symbols ??= fetch(symbols_url).then(async response => {
                    if (!response.ok) throw new Error("Could not load Julia symbols: " + response.status);
                    return Object.entries(await response.json());
                });
                const table = await symbols;
                if (token.isCancellationRequested) return { suggestions: [] };
                const range = new m.Range(line, column - prefix.length, line, column);
                const suggestions = [];
                for (const [name, symbol] of table) {
                    if (!name.startsWith(prefix)) continue;
                    suggestions.push({
                        label: name,
                        detail: symbol,
                        insertText: symbol,
                        kind: m.languages.CompletionItemKind.Text,
                        range,
                    });
                }
                return { suggestions, incomplete: true };
            }
            if (!comm) return { suggestions: [] };

            const word = model.getWordUntilPosition(position);
            const prev_char = text[word.startColumn - 2];
            const response = await comm.send({ text });
            const suggestions = response.map(item => {
                const offset = prev_char === "." && item.insertText.startsWith(".") && item.kind === 16 ? 1 : 0;
                return {
                    kind: item.kind,
                    insertText: item.insertText,
                    label: item.label || item.insertText,
                    range: new m.Range(line, word.startColumn - offset, line, word.endColumn),
                };
            });
            return { suggestions };
        },
    });
    return {
        dispose() {
            provider.dispose();
            comm?.dispose();
        },
    };
}

function move_to_editor(editor) {
    const editorElement = editor.getDomNode();
    if (editorElement) {
        // I think centering is a bit extreme, so we use nearest
        editorElement.scrollIntoView({
            behavior: "smooth", // smooth scrolling
            block: "nearest", // only scroll as much as needed
        });
    }
}

function move_up(editor) {
    const upper_editor = BOOK.get_up(editor);
    if (upper_editor) {
        const upper = upper_editor.editor.editor;
        if (upper) {
            upper.then((upper) => {
                const lastLine = upper.getModel().getLineCount();
                upper.focus();
                upper.setPosition({
                    lineNumber: lastLine,
                    column: 1,
                });
                move_to_editor(upper);
            })
        }
    }
}

function move_down(editor) {
    const lower_editor = BOOK.get_down(editor);
    if (lower_editor) {
        const lower = lower_editor.editor.editor;
        if (lower) {
            lower.then(lower => {
                lower.focus();
                lower.setPosition({
                    lineNumber: 1,
                    column: 1,
                });
                move_to_editor(lower);
            });
        }
    }
}

export function register_cell_editor(eval_editor, uuid) {
    monaco.then((monaco) => {
        eval_editor.editor.editor.then((editor) => {
            BOOK.add_editor(eval_editor, uuid);
            editor.cell_uuid = uuid;
            const cursorAtBottomKey = editor.createContextKey(
                "editorCursorAtBottom",
                false
            );
            const cursorAtTopKey = editor.createContextKey(
                "editorCursorAtTop",
                false
            );
            const update_corsor_context = () => {
                const position = editor.getPosition();
                const lastLine = editor.getModel().getLineCount();
                cursorAtBottomKey.set(position.lineNumber === lastLine);
                cursorAtTopKey.set(position.lineNumber === 1);
            };
            editor.onDidChangeCursorPosition(update_corsor_context);
            update_corsor_context();
            editor.addAction({
                id: `move-up-${uuid}`,
                label: "Move up",
                precondition:
                    "editorTextFocus && !suggestWidgetVisible && editorCursorAtTop",
                keybindings: [monaco.KeyCode.UpArrow],
                run: move_up,
                contextMenuGroupId: "navigation",
            });

            editor.addAction({
                id: `move-down-${uuid}`,
                label: "Move down",
                keybindings: [monaco.KeyCode.DownArrow],
                precondition:
                    "editorTextFocus && !suggestWidgetVisible && editorCursorAtBottom",
                run: move_down,
                contextMenuGroupId: "navigation",
            });
        });
    });
}

export class MonacoDiffEditor {
    constructor(editor_div, original_obs, modified_obs, language, options, theme,
                max_height_obs, min_height) {
        this.editor_div = editor_div;
        this.options = options;
        this.language = language;
        this.theme = theme.value;
        this.original_obs = original_obs;
        this.modified_obs = modified_obs;
        // Height bounds: `min_height` is static (passed as a number); `max_height`
        // is an Observable so the host can swap compact/full without re-mounting.
        // `setMaxHeight` (below) is the imperative entry point any pure-JS toggle
        // (e.g. the chat's Collapsable) can use without round-tripping through
        // the Observable bridge.
        this.min_height = (min_height != null) ? min_height : 100;
        this.max_height = (max_height_obs && max_height_obs.value != null)
                          ? max_height_obs.value : 600;
        // Expose the instance on the container so a sibling JS module (e.g. the
        // BonitoTeam Collapsable for edit-tool bodies) can look it up via the
        // DOM and call `setMaxHeight` without touching the Observable.
        editor_div.__btMonacoDiff = this;
        this.disposed = false;
        this.listeners = [];                // [observable, callback], removed on dispose

        this.listen(theme, (new_theme) => this.set_theme(new_theme));
        if (max_height_obs && max_height_obs.on) {
            this.listen(max_height_obs, (h) => this.setMaxHeight(h));
        }

        this.editor = monaco.then((m) => {
            if (this.disposed) return null;  // its session ended before Monaco loaded
            const diffEditor = m.editor.createDiffEditor(editor_div, {
                ...options,
                language: language,
            });
            hover_factory_global = false;
            // Cache the models so `setMaxHeight` can re-run `updateHeight`
            // without needing the diffEditor's model accessor.
            this.diffEditor = diffEditor;

            // Set initial theme
            this.set_theme(this.theme);

            // Set the original and modified models
            const originalModel = m.editor.createModel(original_obs.value, language);
            const modifiedModel = m.editor.createModel(modified_obs.value, language);
            this.originalModel = originalModel;
            this.modifiedModel = modifiedModel;

            diffEditor.setModel({
                original: originalModel,
                modified: modifiedModel
            });

            this.updateHeight(diffEditor, originalModel, modifiedModel);
            editor_div.style.width = '100%';
            // Monaco's `createDiffEditor` + initial `layout()` can resolve
            // BEFORE the host's `dom_in_js` mount has fully attached this
            // editor_div to its final parent. Monaco then measures a
            // 0-height container and never paints (the editor_div has the
            // right style.height, but the rendered diff is empty). A
            // double-RAF reschedule guarantees we re-layout after the
            // browser has done at least one paint pass, so Monaco picks
            // up the real geometry and renders the diff on the first
            // frame the user sees — no expand-toggle needed.
            requestAnimationFrame(() => requestAnimationFrame(() => {
                if (this.disposed) return;
                this.updateHeight(diffEditor, originalModel, modifiedModel);
            }));

            // Side by side, each pane scrolls sideways on its own.
            const original = diffEditor.getOriginalEditor(), modified = diffEditor.getModifiedEditor();
            pass_wheel_unless_scrollable(editor_div,
                (e) => original.getContainerDomNode().contains(e.target) ? original : modified, this);

            this.listen(original_obs, (text) => {
                originalModel.setValue(text);
                this.updateHeight(diffEditor, originalModel, modifiedModel);
            });
            this.listen(modified_obs, (text) => {
                modifiedModel.setValue(text);
                this.updateHeight(diffEditor, originalModel, modifiedModel);
            });

            // For a host that set `setMaxHeight` before the diff existed (the
            // chat's edit cards).
            editor_div.dispatchEvent(new CustomEvent("monaco-diff-editor-ready", { bubbles: true }));
            return diffEditor;
        });
    }

    listen(obs, callback) {
        obs.on(callback);
        this.listeners.push([obs, callback]);
    }

    // See MonacoEditor.dispose. Waits for a diff in progress: with its models
    // gone, Monaco throws "no diff result available" where nobody catches it.
    dispose() {
        if (this.disposed) return;
        this.disposed = true;
        for (const [obs, callback] of this.listeners) obs.off(callback);
        this.editor_div.dispatchEvent(new CustomEvent("monaco-editor-disposed", { bubbles: true }));
        if (!this.diffEditor) return;
        const { diffEditor, originalModel, modifiedModel } = this;
        Promise.all([monaco, diffEditor.waitForDiff()]).then(([m]) => {
            rebind_hover_factory(m);
            diffEditor.dispose();
            originalModel.dispose();
            modifiedModel.dispose();
        });
    }

    // Imperative compact↔full toggle. Storing the diffEditor + models on
    // `this` (set inside the monaco.then) means we can re-layout without a
    // second `monaco.then` round trip; if called before the editor finished
    // initializing (rare race during fast mount + toggle), this is a no-op
    // and the initial `updateHeight` inside the constructor picks up
    // `this.max_height` then.
    setMaxHeight(h) {
        this.max_height = h;
        if (this.disposed) return;
        if (this.diffEditor && this.originalModel && this.modifiedModel) {
            this.updateHeight(this.diffEditor, this.originalModel, this.modifiedModel);
        }
    }

    updateHeight(diffEditor, originalModel, modifiedModel) {
        const originalLineCount = originalModel.getLineCount();
        const modifiedLineCount = modifiedModel.getLineCount();
        const maxLines = Math.max(originalLineCount, modifiedLineCount);
        const lineHeight = 19;
        const contentHeight = Math.min(
            Math.max(maxLines * lineHeight + 20, this.min_height),
            this.max_height
        );

        this.editor_div.style.height = `${contentHeight}px`;
        // Pass dimensions explicitly. `diffEditor.layout()` without args
        // *should* read the container size, but in inline-diff mode Monaco
        // sometimes keeps its inner scroll viewport pinned at the
        // construction-time size — passing the new height makes it actually
        // grow its visible viewport. The `offsetWidth || 800` fallback
        // covers the construction-race case where the container hasn't
        // measured yet (the double-RAF up in the constructor catches up).
        diffEditor.layout({
            width: this.editor_div.offsetWidth || 800,
            height: contentHeight,
        });
    }

    set_theme(theme) {
        this.theme = theme;
        apply_monaco_theme(theme);
    }
}
