# Shared scaffolding for BonitoBook's Electron end-to-end tests. Mirrors the
# BonitoTeam pattern but targets `Book`/`InlineBook` and the
# `.book-cells-area` / `.cell-editor-container` DOM surface produced by
# `Bonito.jsrender(session, ::Book)`.
#
# Usage from each test file:
#     include("helpers.jl")
#     ctx = TH.open_book(...)        # boots an Electron window over a Book
#     ...                            # eval_js / dom_count / wait_for assertions
#     TH.shutdown(ctx)
#
# All helpers are JSON-safe: every selector is serialised through `JSON.json`
# rather than interpolated, so quotes / special chars in tests can't break the
# generated JS.

module TestHelpers

using Bonito, BonitoBook, JSON, Base64, Dates
using ElectronCall  # registers the electron backend Bonito picks up
const Input = ElectronCall.Testing

input_context(ctx) = Input.TestContext(ctx.disp.window.app, ctx.disp.window.window, false)

function move_mouse(ctx, target)
    input = input_context(ctx)
    x, y = round.(Int, Input.resolve_point(input, target))
    Input.send_input(input, "{type:'mouseMove', x:$x, y:$y}")
    return x, y
end

"""
    send_events(ctx, events, handled; timeout = 5.0)

Send input `events` to the window and return once the page has handled the DOM event
`handled` that the last of them causes, and what its listeners do synchronously (a
click follows its mouseup in the same task; the timeout of 0 runs after both).

`sendInputEvent` only queues an event. Without the wait, what a test does next can
reach the page first: the position of a menu entry is looked up while the click that
opens the menu is still queued, or typed text arrives before the key press sent ahead
of it.
"""
function send_events(ctx, events::Vector{String}, handled::String; timeout::Real = 5.0)
    done = main_process(ctx, """
        await wc.executeJavaScript(`window.__input_handled = new Promise(resolve =>
            window.addEventListener('$handled', () => setTimeout(resolve, 0, true), {capture: true, once: true})); true`);
        for (const event of [$(join(events, ", "))]) wc.sendInputEvent(event);
        return await Promise.race([
            wc.executeJavaScript('window.__input_handled'),
            new Promise(resolve => setTimeout(resolve, $(round(Int, 1000 * timeout)), false)),
        ]);
        """)
    done === true || error("The page did not handle the $handled event within $timeout s")
    return nothing
end

function click_mouse(ctx, target)
    x, y = round.(Int, Input.resolve_point(input_context(ctx), target))
    send_events(ctx, [
        "{type:'mouseMove', x:$x, y:$y}",
        "{type:'mouseDown', x:$x, y:$y, button:'left', clickCount:1}",
        "{type:'mouseUp', x:$x, y:$y, button:'left', clickCount:1}",
    ], "mouseup")
    return true
end

function keyboard(ctx, key; modifiers = String[])
    send_events(ctx, [JSON.json((; type, keyCode=key, modifiers)) for type in ("keyDown", "keyUp")], "keyup")
    return nothing
end

function raw_key(ctx, key, code, keycode; modifiers=0)
    event = JSON.json((; key, code, windowsVirtualKeyCode=keycode, modifiers))
    main_process(ctx, """
        const alreadyAttached = wc.debugger.isAttached();
        if (!alreadyAttached) wc.debugger.attach('1.3');
        try {
            const event = $event;
            await wc.debugger.sendCommand('Input.dispatchKeyEvent', {type: 'rawKeyDown', ...event});
            await wc.debugger.sendCommand('Input.dispatchKeyEvent', {type: 'keyUp', ...event});
        } finally {
            if (!alreadyAttached) wc.debugger.detach();
        }
        return true;
        """)
    return nothing
end

select_all(ctx) = raw_key(ctx, "a", "KeyA", 65; modifiers=2)

# ── Markdown fixtures ────────────────────────────────────────────────────────

"""
    julia_cell(source; show_editor=true, show_output=true, show_logging=false, id=nothing)

Return the source text for one fenced Julia cell. `id` is optional —
if provided the loader will reuse it, otherwise BonitoBook assigns one.
"""
function julia_cell(source::AbstractString;
                    show_editor::Bool=true,
                    show_output::Bool=true,
                    show_logging::Bool=false,
                    id::Union{Nothing,Int}=nothing)
    pieces = ["editor=$(show_editor)",
              "logging=$(show_logging)",
              "output=$(show_output)"]
    id === nothing || push!(pieces, "id=$id")
    return string("```julia (", join(pieces, ", "), ")\n", source, "\n```\n")
end

"""
    markdown_cell(text; id=nothing)

Return raw markdown text (no fence) — BonitoBook turns each paragraph /
heading into a markdown cell on load.
"""
markdown_cell(text::AbstractString) = string(text, "\n\n")

"""
    write_book(dir, name; body)

Write a markdown book to `joinpath(dir, "\$(name).md")` and return its
absolute path. `body` is the full document content (you compose it from
`julia_cell` + `markdown_cell` or supply it directly).
"""
function write_book(dir::AbstractString, name::AbstractString; body::AbstractString)
    file = joinpath(dir, "$(name).md")
    write(file, body)
    return file
end

"""
    big_book_body(n_julia, n_markdown; mix=true)

Generate a long body that mixes Julia and markdown blocks. The Julia
cells evaluate fast (just an integer) so loading the book doesn't take
forever, but there are enough of them to exercise virtual layout.
"""
function big_book_body(n_julia::Int, n_markdown::Int; mix::Bool=true)
    io = IOBuffer()
    println(io, "# Stress book\n")
    n_total = n_julia + n_markdown
    julia_left, md_left = n_julia, n_markdown
    for i in 1:n_total
        do_julia = mix ? (julia_left > 0 && (md_left == 0 || iseven(i))) : (i <= n_julia)
        if do_julia && julia_left > 0
            print(io, julia_cell("$(i)  # cell-$(i)"))
            julia_left -= 1
        else
            print(io, markdown_cell("## Section $(i)\n\nSome **bold** text with a list:\n\n- alpha-$(i)\n- beta-$(i)\n- gamma-$(i)"))
            md_left -= 1
        end
    end
    return String(take!(io))
end

# ── Electron window lifecycle ────────────────────────────────────────────────

"""
    open_book(file; folder=nothing, devtools=false, width=1280, height=900) -> ctx

Boot a fresh Electron window pointed at `Book(file)`. Returns a
NamedTuple `(disp, app, session, book)` for the assertion helpers.

`folder` lets a caller force the bbook folder (so two windows can share a
book on disk). `devtools=true` opens Chromium devtools — useful when
debugging a failing assertion locally; never check in.
"""
function open_book(file::AbstractString;
                   folder::Union{Nothing,AbstractString}=nothing,
                   devtools::Bool=false,
                   width::Int=1280,
                   height::Int=900)
    book = BonitoBook.Book(file; folder=folder)
    return open_book(book; devtools=devtools, width=width, height=height)
end

"""
    open_book(book::Book; devtools=false, width=1280, height=900)

Same as the file variant, but reuses an already-constructed Book. Useful
when a test needs to manipulate `book.cells` before display, or share a
Book across two electron windows.
"""
function open_book(book::BonitoBook.Book;
                   devtools::Bool=false,
                   width::Int=1280,
                   height::Int=900)
    # `show: false` keeps the suite headless. `--ozone-platform=x11` is the
    # same workaround the BonitoTeam tests use: Electron 28+ defaults to
    # Wayland in a Wayland session, but offscreen `capturePage` on a
    # `show:false` window returns a never-resolving Promise after the first
    # call on Wayland. X11 (via XWayland when needed) gives a stable
    # offscreen surface so repeat screenshots work.
    disp = Bonito.use_electron_display(;
        devtools,
        options = Dict{String,Any}(
            "show"   => false,
            "width"  => width,
            "height" => height,
            # A hidden window paints no frames: no layout after a resize, no
            # ResizeObserver, no requestAnimationFrame. Rendering offscreen
            # keeps all of that running, as in a window a user looks at.
            "webPreferences" => Dict{String,Any}("offscreen" => true, "backgroundThrottling" => false),
        ),
        # Use the same software WebGL renderer on desktop and Xvfb.
        electron_args = ["--ozone-platform=x11", "--use-angle=swiftshader", "--enable-unsafe-swiftshader"],
    )
    app = Bonito.App(() -> book; title = "BonitoBook test")
    display(disp, app)
    session = app.session[]
    # Install an error sink so a test can assert "no JS errors fired". The window is
    # hidden and paints no frames, so a CSS transition would never reach its end:
    # without transitions, a computed style is the final one at once.
    run(disp.window, """
        document.head.appendChild(Object.assign(document.createElement('style'),
            {textContent: '*, *::before, *::after { transition: none !important; }'}));
        window.__errs = [];
        // Not an error of the page: the browser reports this when an observer's
        // callback resizes something observed (Monaco laying itself out), and
        // delivers the rest in the next frame.
        const benign = (message) => message.startsWith('ResizeObserver loop completed');
        window.addEventListener('error', e => benign(String(e.message)) || window.__errs.push(String(e.message)));
        window.addEventListener('unhandledrejection',
            e => window.__errs.push('unhandled: ' + (e.reason && e.reason.message || e.reason)));
    """)
    # The Book mounts asynchronously (Monaco loads via ES6Module promise).
    # Wait for the cells area or at least one cell container to appear so
    # subsequent assertions don't race the initial render.
    wait_for_native(disp.window, """
        document.querySelector('.book-cells-area') !== null
    """; timeout = 30.0)
    return (; disp, app, session, book)
end

"Tear down the window. Always call from a `finally` block."
function shutdown(ctx)
    try
        close(ctx.disp)
    catch
    end
    try
        close(ctx.book.runner)
    catch
    end
    # Every `open_book` starts an Electron process of its own, and closing the
    # display only closes the window: without this, each test file left one behind.
    close(ctx.disp.window; close_app = true)
    return nothing
end

"""
    set_window_size(ctx, w, h)

Force the renderer viewport via Chromium device-emulation. We avoid
`BrowserWindow.setSize` because on Linux/offscreen it only shrinks the
viewport (a 480→1280 cycle leaves `window.innerWidth` stuck at 480) and
is subject to OS / window-manager minimum sizes that bypass our
`@media (max-width: 480px)` breakpoint test.
"""
function set_window_size(ctx, w::Int, h::Int)
    win_id = ctx.disp.window.window.id
    run(ctx.disp.window.app, """
        const win = electron.BrowserWindow.fromId($win_id);
        win.webContents.enableDeviceEmulation({
            screenPosition: 'desktop',
            screenSize:  { width: $w, height: $h },
            viewSize:    { width: $w, height: $h },
            deviceScaleFactor: 0,
            scale: 1,
        });
        win.setMinimumSize(0, 0);
        win.setSize($w, $h);
        win.setContentSize($w, $h);
        null
    """)
    # Resize is async; wait for the renderer's reported width to catch up.
    deadline = time() + 2
    while time() < deadline
        try
            iw = run(ctx.disp.window, "window.innerWidth")
            iw isa Number && abs(iw - w) < 30 && break
        catch
        end
        sleep(0.05)
    end
    return nothing
end

# ── Touch screens ────────────────────────────────────────────────────────────
# As in BonitoAgents' test kit, a phone is the browser's own device emulation and
# fingers are raw touch events, both through the DevTools protocol. The page then
# is narrow and reports `(pointer: coarse)` and `(hover: none)`, and the browser
# handles a touch as it handles one on a real screen: a drag scrolls unless the
# page claims it.

"Run JavaScript in Electron's main process with `wc`, the web contents of the window."
function main_process(ctx, code::AbstractString)
    win_id = ctx.disp.window.window.id
    return run(ctx.disp.window.app, """(async () => {
        const wc = electron.BrowserWindow.fromId($win_id).webContents;
        $code
    })()""")
end

"""
    emulate_phone(f, ctx; width = 390, height = 844)

Run `f()` while the window is a phone of `width` x `height` CSS pixels with a touch
screen. The window is a desktop one again afterwards, also when `f` throws.
"""
function emulate_phone(f, ctx; width::Int = 390, height::Int = 844)
    main_process(ctx, """
        if (!wc.debugger.isAttached()) wc.debugger.attach('1.3');
        await wc.debugger.sendCommand('Emulation.setDeviceMetricsOverride',
            {width: $width, height: $height, deviceScaleFactor: 2, mobile: true});
        await wc.debugger.sendCommand('Emulation.setTouchEmulationEnabled', {enabled: true, maxTouchPoints: 5});
        return true;
    """)
    try
        wait_for(ctx, "Math.abs(window.innerWidth - $width) <= 2 && matchMedia('(pointer: coarse)').matches"; timeout = 5.0) ||
            error("the window did not become a phone")
        return f()
    finally
        main_process(ctx, """
            await wc.debugger.sendCommand('Emulation.setTouchEmulationEnabled', {enabled: false});
            await wc.debugger.sendCommand('Emulation.clearDeviceMetricsOverride');
            wc.debugger.detach();
            return true;
        """)
    end
end

"""
    touch(ctx, events)

Send touch events: `events` is JavaScript that awaits `T(type, x, y)` calls, with
`type` one of `'touchStart'`, `'touchMove'`, `'touchEnd'`.
"""
touch(ctx, events::AbstractString) = main_process(ctx, """
    const T = (type, x, y) => wc.debugger.sendCommand('Input.dispatchTouchEvent',
        {type, touchPoints: type === 'touchEnd' ? [] : [{x, y}]});
    $events
    return true;
""")

"Tap the point `(x, y)` of the window with one finger."
function tap(ctx, x::Real, y::Real)
    touch(ctx, "await T('touchStart', $x, $y); await T('touchEnd', $x, $y);")
    sleep(0.3)      # the click that follows a tap
    return nothing
end

"""
    visible_centre(ctx, selector) -> (x, y) or nothing

The middle of the first match of `selector` that takes up space and whose middle is
inside the window.
"""
function visible_centre(ctx, selector::AbstractString)
    found = eval_js(ctx, """
        (() => {
            for (const el of document.querySelectorAll($(JSON.json(selector)))) {
                const r = el.getBoundingClientRect();
                const x = r.x + r.width / 2, y = r.y + r.height / 2;
                if (r.width > 0 && r.height > 0 && x > 0 && x < innerWidth && y > 0 && y < innerHeight) return [x, y];
            }
            return null;
        })()
    """)
    return found === nothing ? nothing : (Float64(found[1]), Float64(found[2]))
end

"Where the matches of `selector` are, for the message of a failed tap or drag."
where_are(ctx, selector::AbstractString) = eval_js(ctx, """
    JSON.stringify({window: [innerWidth, innerHeight], matches: [...document.querySelectorAll($(JSON.json(selector)))].map((el) => {
        const r = el.getBoundingClientRect();
        return [Math.round(r.x), Math.round(r.y), Math.round(r.width), Math.round(r.height)];
    })})
""")

"Tap the first match of `selector` that is on the screen; an error if there is none."
function tap(ctx, selector::AbstractString)
    centre = visible_centre(ctx, selector)
    centre === nothing && error("nothing to tap: no $selector on the screen. $(where_are(ctx, selector))")
    return tap(ctx, centre...)
end

"""
    swipe(ctx, distance; x, y, steps = 12)

Drag one finger from `(x, y)` upwards by `distance` pixels, as to scroll down. The
finger rests before it lifts, so nothing keeps moving afterwards.
"""
function swipe(ctx, distance::Real; x::Real, y::Real, steps::Int = 12)
    touch(ctx, """
        await T('touchStart', $x, $y);
        for (let i = 1; i <= $steps; i++) {
            await new Promise((r) => setTimeout(r, 16));
            await T('touchMove', $x, $y - $distance * i / $steps);
        }
        await new Promise((r) => setTimeout(r, 200));
        await T('touchEnd', $x, $(y - distance));
    """)
    sleep(0.2)
    return nothing
end

"The scroll position of the cells."
cells_scroll(ctx) = eval_js(ctx, "document.querySelector('.book-cells-area').scrollTop")

"""
    scrolled_by(ctx, selector; distance = 200) -> pixels

Put the first match of `selector` in the middle of the screen, drag a finger upwards
from its middle, and return how far the cells scrolled.
"""
function scrolled_by(ctx, selector::AbstractString; distance::Real = 200)
    eval_js(ctx, "document.querySelector($(JSON.json(selector))).scrollIntoView({block: 'center'}), 1")
    sleep(0.3)
    centre = visible_centre(ctx, selector)
    centre === nothing && error("nothing to drag from: no $selector on the screen. $(where_are(ctx, selector))")
    before = cells_scroll(ctx)
    swipe(ctx, distance; x = centre[1], y = centre[2])
    return cells_scroll(ctx) - before
end

"Insert `text` where the keyboard focus is, as a paste or an on-screen keyboard does."
insert_text(ctx, text::AbstractString) = main_process(ctx, "await wc.insertText($(JSON.json(text))); return true;")

# ── JS evaluation / DOM probes ───────────────────────────────────────────────

"Run a JS expression in the renderer; return the JSON-decoded value."
eval_js(ctx, code::AbstractString) = run(ctx.disp.window, code)

"Number of elements matching `selector`."
dom_count(ctx, selector::AbstractString) =
    eval_js(ctx, "document.querySelectorAll($(JSON.json(selector))).length")

"True iff at least one element matches `selector`."
dom_exists(ctx, selector::AbstractString) =
    eval_js(ctx, "document.querySelector($(JSON.json(selector))) !== null")

"BoundingClientRect of the first match (or `nothing`)."
function dom_rect(ctx, selector::AbstractString)
    return eval_js(ctx, """
        (() => {
            const el = document.querySelector($(JSON.json(selector)));
            if (!el) return null;
            const r = el.getBoundingClientRect();
            return {x: r.x, y: r.y, w: r.width, h: r.height,
                    top: r.top, bottom: r.bottom, left: r.left, right: r.right};
        })()
    """)
end

"Inner text of the first match (or `nothing`)."
dom_text(ctx, selector::AbstractString) = eval_js(ctx, """
    (() => {
        const el = document.querySelector($(JSON.json(selector)));
        return el ? el.innerText : null;
    })()
""")

"""
    wait_for(ctx, predicate_js; timeout=5.0, interval=0.05)

Poll a JS expression that returns boolean. Returns true the moment the
expression yields `true`, false on timeout.
"""
function wait_for(ctx, predicate_js::AbstractString;
                  timeout::Real = 5.0, interval::Real = 0.05)
    deadline = time() + timeout
    while time() < deadline
        try
            eval_js(ctx, "(() => { return ($predicate_js); })()") === true && return true
        catch
            # JS may throw transiently mid-render; just keep polling.
        end
        sleep(interval)
    end
    return false
end

"Variant of `wait_for` that takes a raw EWindow (used inside `open_book`)."
function wait_for_native(win, predicate_js::AbstractString;
                         timeout::Real = 5.0, interval::Real = 0.05)
    deadline = time() + timeout
    while time() < deadline
        try
            run(win, "(() => { return ($predicate_js); })()") === true && return true
        catch
        end
        sleep(interval)
    end
    return false
end

"""
    throttle_cpu(ctx, rate)

Slow the page's CPU down `rate` times (1 for full speed), as on a busy CI
machine. Races between the page and Julia that a fast machine hides show up.
"""
function throttle_cpu(ctx, rate::Integer)
    id = ctx.disp.window.window.id
    run(ctx.disp.window.app, """(async () => {
        const contents = electron.BrowserWindow.fromId($id).webContents;
        if (!contents.debugger.isAttached()) contents.debugger.attach('1.3');
        await contents.debugger.sendCommand('Emulation.setCPUThrottlingRate', {rate: $rate});
        return true;
    })()""")
    return nothing
end

"""
    registered_editors(ctx)

How many cell editors the page's Monaco module keeps (`BOOK.editors`).
"""
function registered_editors(ctx)
    return run(ctx.disp.window, """(async () => {
        const url = performance.getEntriesByType('resource').map(entry => entry.name).find(name => name.includes('Monaco.bundled.js'));
        const module = await import(url);
        return Object.keys(module.BOOK.editors).length;
    })()""")
end

"Returns the JS error sink contents (empty list if no errors fired)."
function js_errors(ctx)
    e = eval_js(ctx, "window.__errs || []")
    return e === nothing ? Any[] : e
end

# ── Screenshots ──────────────────────────────────────────────────────────────

"""
    screenshot(ctx; path=tempname()*".png") -> path

Save a PNG of the current Electron viewport via `webContents.capturePage`.
"""
function screenshot(ctx; path::AbstractString = tempname() * ".png")
    win_id = ctx.disp.window.window.id
    b64 = run(ctx.disp.window.app, """
        (async () => {
            const win = electron.BrowserWindow.fromId($win_id);
            const img = await win.webContents.capturePage();
            return img.toPNG().toString('base64');
        })()
    """)
    b64 isa AbstractString || error("screenshot returned non-string: $(typeof(b64))")
    write(path, Base64.base64decode(b64))
    return path
end

function emit_screenshot(ctx; label::AbstractString = "")
    directory = get(ENV, "BONITOBOOK_SCREENSHOTS", "")
    path = if isempty(directory) || isempty(label)
        screenshot(ctx)
    else
        filename = strip(replace(lowercase(label), r"[^a-z0-9]+" => "-"), '-')
        screenshot(ctx; path=joinpath(mkpath(directory), filename * ".png"))
    end
    println("--- ", isempty(label) ? "screenshot" : label, " saved → ", path, " ---")
    return path
end

# ── Driving the Julia side directly ──────────────────────────────────────────

"""
    insert_julia_cell!(ctx, source; pos=:end)

Insert a new Julia cell on the Julia side (mirroring what the +-menu
does in the UI), via the public `insert_cell_at!`. Returns the
`CellEditor`. After this, wait_for the new container to appear in the
DOM before asserting on it — the DOM update is async.
"""
function insert_julia_cell!(ctx, source::AbstractString;
                              pos = :end, language::AbstractString = "julia")
    book = ctx.book
    editor = if language == "markdown"
        BonitoBook.CellEditor(String(source), language, book.runner;
                              show_editor=false, show_output=true,
                              theme=book.monaco_theme)
    else
        BonitoBook.CellEditor(String(source), language, book.runner;
                              theme=book.monaco_theme)
    end
    BonitoBook.insert_cell_at!(book, editor, pos)
    return editor
end

"""
    delete_cell!(ctx, editor)

Delete a cell via the public API and wait for the DOM container to be
removed. Returns true on confirmed removal, false on timeout.
"""
function delete_cell!(ctx, editor::BonitoBook.CellEditor; timeout::Float64 = 5.0)
    container_id = "$(editor.uuid)-container"
    Base.delete!(ctx.book, editor)
    return wait_for(ctx,
        "document.getElementById($(JSON.json(container_id))) === null";
        timeout = timeout)
end

"""
    cell_run!(ctx, editor)

Trigger a cell evaluation through the runner (same path `run-from-newest`
takes on the JS side, minus the Monaco round-trip).
"""
cell_run!(ctx, editor::BonitoBook.CellEditor) = BonitoBook.run!(editor.editor)

"""
    cell_run_sync!(editor)

Block until a cell finishes evaluating. Useful for race-condition tests
where we want a deterministic "executed" baseline.
"""
cell_run_sync!(editor::BonitoBook.CellEditor) = BonitoBook.run_sync!(editor.editor)

"""
    wait_runner_idle(book; timeout=20.0)

Block until `book.runner.task_queue` is empty (i.e. every queued cell
has finished). Returns true on idle, false on timeout.
"""
function wait_runner_idle(book::BonitoBook.Book; timeout::Float64 = 20.0)
    deadline = time() + timeout
    while time() < deadline
        isempty(book.runner.task_queue) && return true
        sleep(0.05)
    end
    return false
end

# ── Test driver ──────────────────────────────────────────────────────────────

"""
    @test_eq actual expected

PASS/FAIL line, never raises — every assertion in the file runs so one
failure doesn't mask the rest. Mirrors the BonitoTeam style.
"""
macro test_eq(actual, expected)
    actual_str   = string(actual)
    expected_str = string(expected)
    quote
        local a = $(esc(actual))
        local e = $(esc(expected))
        if isequal(a, e)
            println("  PASS  $($(actual_str)) == $($(expected_str))  ($(repr(a)))")
            true
        else
            println("  FAIL  $($(actual_str)) == $($(expected_str))")
            println("        actual:   $(repr(a))")
            println("        expected: $(repr(e))")
            false
        end
    end
end

"As `@test_eq` but checks `actual` is truthy (`true` or a positive number)."
macro test_true(actual)
    actual_str = string(actual)
    quote
        local a = $(esc(actual))
        if a === true || (a isa Number && a > 0)
            println("  PASS  $($(actual_str))  ($(repr(a)))")
            true
        else
            println("  FAIL  $($(actual_str))")
            println("        actual: $(repr(a))")
            false
        end
    end
end

"Run a function under a banner. Use as `TH.section(\"label\") do ... end`."
function section(f, label::AbstractString)
    println("\n==> $label")
    return f()
end

# The runtests.jl harness peeks at this after each include() to build a
# cross-file summary. Test files call `TH.report!("label", results)`
# from their finally block; that pushes one entry per call.
const TIER_RESULTS = Tuple{String,Int,Int}[]   # (label, pass, fail)

"""
    report!(label, results)

Print the per-file summary and append the tally to `TH.TIER_RESULTS`
so the harness can produce a cross-file roll-up.
"""
function report!(label::AbstractString, results::AbstractVector)
    println("\n", "="^60)
    pass = count(p -> p.second, results)
    fail = length(results) - pass
    println("$label: $pass passed, $fail failed")
    for (name, ok) in results
        ok || println("  FAIL  $name")
    end
    push!(TIER_RESULTS, (String(label), pass, fail))
    return (pass, fail)
end

end # module TestHelpers

const TH = TestHelpers
