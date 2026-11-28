# Rendering across viewport widths.
#
# The cells are one column: as wide as `--editor-width` allows (90ch) and never
# wider than the window, at any width. Below 640px the toolbar keeps only its
# main actions (`.wide-only` is hidden; the menu holds the rest).
#
# We boot a content-rich book that exercises:
#   - Julia code cells with output
#   - Markdown cells with bold + lists + a code fence
#   - "Hard-to-wrap" content: an unbreakable long URL, a wide table, and
#     a long single-line julia expression
# …then cycle through viewport sizes and verify each one:
#   - layout doesn't overflow horizontally (the canonical mobile
#     regression is a fixed-width editor or unbreakable URL spilling
#     past the viewport — the scrollWidth check catches it)
#   - the cell column and the editors fit the window
#   - the +-menu (`.new-cell-plus` + `.new-cell-buttons`) is in-frame
#   - .markdown-body's break-word rules computed in (verified via
#     getComputedStyle, since the visible effect can be subtle)
#   - tap targets meet a minimum size (~24px) for finger-friendly UI
#   - the toolbar fits, and book-cells-area remains scrollable at every width
#   - we can take a screenshot at each size for visual diffing
#
# We don't unit-test individual CSS rules — the assertions look at the
# observable side-effects in the rendered DOM, which is what users see.
isdefined(Main, :TH) || include(joinpath(@__DIR__, "helpers.jl"))

results = Pair{String,Bool}[]
record(name, ok) = push!(results, name => ok)

# The fixture: a mix of normal content plus three hostile-to-wrap items
# (long URL, wide markdown table, long single-line julia). The URL has
# no break opportunities, so only `word-break: break-word` lets the
# browser break it; without that rule, scrollWidth jumps past viewport.
const LONG_URL = "https://example.com/very/long/path/that/has/no/break/opportunities/" *
                 "and/will/blow/past/a/mobile/viewport/unless/word-break/is/configured/" *
                 "correctly/on/the/markdown-body/container/here/now/please/work"
const LONG_JULIA_LINE = "sum([" * join(["i^2" for i in 1:80], ", ") * "])"

tmp  = mktempdir()
file = TH.write_book(tmp, "render"; body = """
# Rendering test

A document with **mixed** content to stress the breakpoint CSS.

```julia (editor=true, logging=false, output=true)
1 + 1
```

Some markdown with a list:

  - one
  - two
  - three

A reference that must wrap on mobile: $(LONG_URL)

A wide table (5 columns) to test horizontal containment:

| Column-A | Column-B | Column-C | Column-D | Column-E |
| -------- | -------- | -------- | -------- | -------- |
| alpha    | beta     | gamma    | delta    | epsilon  |
| eta      | theta    | iota     | kappa    | lambda   |
| mu       | nu       | xi       | omicron  | pi       |

```julia (editor=true, logging=false, output=true)
collect(1:5)
```

A *second* markdown block with `inline code` and a Julia fence below.

```julia
# This is just decorative — no executor, rendered via Monaco read-only
function example(x)
    x * 2
end
```

```julia (editor=true, logging=false, output=true)
$(LONG_JULIA_LINE)
```

```julia (editor=true, logging=false, output=true)
"the answer is \$(6 * 7)"
```
""")

ctx = TH.open_book(file)

# Read a CSS custom property off the root element (`:root`). Returns
# the trimmed string, or "" if not set / no element.
function root_var(ctx, name::AbstractString)
    return TH.eval_js(ctx, """
        (() => {
            const v = getComputedStyle(document.documentElement)
                        .getPropertyValue($(repr(name))).trim();
            return v;
        })()
    """)
end

# Read a computed CSS property off the first element matching `selector`.
# Returns the trimmed string, or "" if no match.
function computed_style(ctx, selector::AbstractString, prop::AbstractString)
    return TH.eval_js(ctx, """
        (() => {
            const el = document.querySelector($(repr(selector)));
            if (!el) return "";
            return getComputedStyle(el).getPropertyValue($(repr(prop))).trim();
        })()
    """)
end

# BoundingClientRect of the first match that takes up space (a hidden
# element has an empty rect), or `nothing`.
function visible_rect(ctx, selector::AbstractString)
    return TH.eval_js(ctx, """
        (() => {
            for (const el of document.querySelectorAll($(repr(selector)))) {
                const r = el.getBoundingClientRect();
                if (r.width > 0 && r.height > 0) return {w: r.width, h: r.height, left: r.left, right: r.right, top: r.top, bottom: r.bottom};
            }
            return null;
        })()
    """)
end

# Width of the documentElement (== outer viewport width in px).
inner_width(ctx) = TH.eval_js(ctx, "window.innerWidth")

# Horizontal overflow detector: page-level scrollbar would appear if
# the document's scrollWidth exceeds the viewport. We don't iterate
# descendant bounding rects because Monaco renders internal layers
# at 16777216 px (its virtual canvas) which are clipped by
# `overflow:hidden` on their wrappers and never reach the user.
overflows_x(ctx) = TH.eval_js(ctx, """
    (() => {
        const docw  = document.documentElement.scrollWidth;
        const bodyw = document.body ? document.body.scrollWidth : docw;
        return Math.max(docw, bodyw) > window.innerWidth + 1;
    })()
""")

# Bounding rects for VISIBLE `.small-button`s (tap-target audit).
# `visibility: hidden` cluster members (the +-menu's collapsed
# .new-cell-buttons children, the sidebar's hidden tab content)
# report a zero-size rect; including those would always fail the
# >=24px floor since their "size" is 0x0 in CSS terms.
small_button_rects(ctx) = TH.eval_js(ctx, """
    Array.from(document.querySelectorAll('.small-button'))
        .map(el => {
            const r = el.getBoundingClientRect();
            return {w: r.width, h: r.height, left: r.left, right: r.right};
        })
        .filter(r => r.w > 0 && r.h > 0)
""")

# Check every element matching selector fits within the viewport's
# horizontal band [-margin, viewportWidth+margin]. Returns the count
# that pokes outside. Useful for catching the hover-buttons / sidebar
# regression where an absolutely-positioned cluster ends up off-screen.
function offscreen_x_count(ctx, selector::AbstractString; margin::Int = 0)
    return TH.eval_js(ctx, """
        (() => {
            const vw = window.innerWidth;
            const m  = $margin;
            let n = 0;
            for (const el of document.querySelectorAll($(repr(selector)))) {
                const r = el.getBoundingClientRect();
                // Only count visible elements (some are hidden via .hide-* classes).
                if (r.width === 0 && r.height === 0) continue;
                if (r.right < -m || r.left > vw + m) n++;
            }
            return n;
        })()
    """)
end

try
    TH.section("Desktop (1280x900) baseline") do
        TH.set_window_size(ctx, 1280, 900)
        sleep(0.2)
        record("viewport reports 1280px",
               @TH.test_true (abs(inner_width(ctx) - 1280) < 5))
        # `--editor-width` defaults to 90ch — outside the tablet breakpoint
        # there shouldn't be a vw override.
        editor_width = root_var(ctx, "--editor-width")
        record("desktop --editor-width is the ch-based default (`$(editor_width)`)",
               @TH.test_true (occursin("ch", editor_width)))
        # The column is capped by that width and sits in the middle of the window.
        column = TH.dom_rect(ctx, ".book-cells")
        record("desktop: the cell column is narrower than the window and centered",
               @TH.test_true (column !== nothing && column["w"] < 1100 && abs((column["left"] + column["right"]) / 2 - 640) < 15))
        global desktop_radii = (root_var(ctx, "--border-radius-large"), root_var(ctx, "--border-radius-small"))
        # No horizontal overflow — the whole book fits in viewport.
        record("no horizontal overflow at 1280px",
               @TH.test_eq overflows_x(ctx) false)
        # Cells-area must be scrollable.
        rect = TH.dom_rect(ctx, ".book-cells-area")
        record("book-cells-area has a positive height",
               @TH.test_true (rect !== nothing && rect["h"] > 50))
        # Every cell container is present.
        n_cells = TH.dom_count(ctx, ".cell-editor-container")
        record("all cell containers rendered ($(n_cells))",
               @TH.test_true (n_cells >= 5))
        TH.emit_screenshot(ctx; label = "rendering — desktop 1280")
    end

    TH.section("Tablet (760x900) — the column narrows with the window") do
        TH.set_window_size(ctx, 760, 900)
        sleep(0.2)  # let the media query take effect
        record("viewport reports 760px",
               @TH.test_true (abs(inner_width(ctx) - 760) < 5))
        # the width variable is the cap of the column, at every window width
        editor_width = root_var(ctx, "--editor-width")
        record("tablet --editor-width is still the ch-based cap (`$(editor_width)`)",
               @TH.test_true (occursin("ch", editor_width)))
        ed_rect = visible_rect(ctx, ".monaco-editor-div")
        record("editor fits the 760px window",
               @TH.test_true (ed_rect !== nothing && 300 < ed_rect["w"] <= 760 && ed_rect["left"] >= 0 && ed_rect["right"] <= 760))
        record("no horizontal overflow at 760px",
               @TH.test_eq overflows_x(ctx) false)
        # above 640px the toolbar shows its buttons for the style and the files
        record("toolbar shows the style button at 760px",
               @TH.test_true (visible_rect(ctx, ".small-button.edit-style") !== nothing))
        TH.emit_screenshot(ctx; label = "rendering — tablet 760")
    end

    TH.section("Narrow (600x900) — the toolbar keeps its main actions") do
        TH.set_window_size(ctx, 600, 900)
        sleep(0.2)
        record("toolbar hides the style button at 600px (the menu has it)",
               @TH.test_true (visible_rect(ctx, ".small-button.edit-style") === nothing))
        record("toolbar still shows run all at 600px",
               @TH.test_true (visible_rect(ctx, ".small-button.run-all") !== nothing))
        menu = visible_rect(ctx, ".book-more-menu .bw-menu-trigger")
        record("the menu button is inside the 600px window",
               @TH.test_true (menu !== nothing && menu["right"] <= 600))
        record("no horizontal overflow at 600px",
               @TH.test_eq overflows_x(ctx) false)
    end

    TH.section("Mobile (420x900) — +-menu visible, URL wraps") do
        TH.set_window_size(ctx, 420, 900)
        sleep(0.3)
        record("viewport reports 420px",
               @TH.test_true (abs(inner_width(ctx) - 420) < 5))
        # the corners of the cells are the same on every screen
        record("the radius variables do not depend on the width",
               @TH.test_eq (root_var(ctx, "--border-radius-large"), root_var(ctx, "--border-radius-small")) desktop_radii)

        # The +-menu has two pieces: `.new-cell-plus` (the + in the middle
        # of the line between two cells) and `.new-cell-buttons` (one per
        # language, next to it, shown on hover). Both must be inside the
        # window.
        plus_rect = TH.dom_rect(ctx, ".new-cell-plus")
        record("new-cell-plus is inside the 420px window",
               @TH.test_true (plus_rect !== nothing && 0 <= plus_rect["left"] && plus_rect["right"] <= 420))
        # The buttons cluster is `visibility: hidden` until the
        # `.new-cell-menu` hovers. It still has a layout rect, so we can
        # check it without simulating hover.
        ncb_rect = TH.dom_rect(ctx, ".new-cell-buttons")
        record("new-cell-buttons is inside the 420px window",
               @TH.test_true (ncb_rect !== nothing && 0 <= ncb_rect["left"] && ncb_rect["right"] <= 420))

        # The single most likely mobile regression: a long unbreakable
        # URL in a markdown cell pokes past the viewport. The CSS rule
        # at @media (max-width: 480px) sets:
        #   .markdown-body { overflow-wrap: break-word; word-break: break-word }
        # Verify both made it onto the computed style. (Browsers can
        # normalise the `word-break` value — Chromium reports it as
        # `break-word`; we accept any "break-word"-containing value.)
        ow = computed_style(ctx, ".markdown-body", "overflow-wrap")
        wb = computed_style(ctx, ".markdown-body", "word-break")
        record(".markdown-body overflow-wrap == `break-word` (`$(ow)`)",
               @TH.test_eq ow "break-word")
        record(".markdown-body word-break contains `break-word` (`$(wb)`)",
               @TH.test_true occursin("break-word", wb))

        # The hostile-to-wrap content must not push the viewport out.
        # This is the canonical regression the word-break rule prevents;
        # without it, the page would acquire a horizontal scrollbar.
        record("no horizontal overflow at 420px (long URL + wide table)",
               @TH.test_eq overflows_x(ctx) false)

        # The monaco editor itself should not exceed the viewport
        # width. Tables that overflow are a known case — they live
        # inside .markdown-body but their own width can exceed 420 if
        # the user squeezes too hard. The table is allowed to scroll
        # within its container as long as the page doesn't.
        ed_rect = visible_rect(ctx, ".monaco-editor-div")
        record("editor fits in the 420px window",
               @TH.test_true (ed_rect !== nothing && 200 < ed_rect["w"] <= 420 && ed_rect["left"] >= 0 && ed_rect["right"] <= 420))

        # `.hover-buttons` (per-cell bar) is absolutely positioned. On
        # mobile it should still sit within the viewport.
        n_off = offscreen_x_count(ctx, ".hover-buttons"; margin = 10)
        record("no .hover-buttons offscreen at mobile (offscreen count: $(n_off))",
               @TH.test_eq n_off 0)

        # The book has no side menu: the files open from the toolbar.
        record("no vertical sidebar in the page",
               @TH.test_eq TH.dom_count(ctx, ".sidebar-main-container.vertical") 0)

        # Tap-target audit: every visible `.small-button` should be at
        # least 24x24 px. 24px is below Material's 48dp recommendation
        # but our current padding gives ~30px naturally, so 24 is a
        # safe floor: a regression that shrinks the icon or padding
        # below ergonomic territory still trips this.
        rects = small_button_rects(ctx)
        small_buttons_ok = all(r -> r["w"] >= 24 && r["h"] >= 24, rects)
        record("every .small-button >= 24x24 px ($(length(rects)) checked)",
               @TH.test_true small_buttons_ok)

        TH.emit_screenshot(ctx; label = "rendering — mobile 420")
    end

    TH.section("Mobile interaction: clicking `+` inserts a cell into the DOM") do
        # End-to-end UI click. Drives the full round-trip:
        #   .new-cell-plus.onclick → $(plus_value).notify(true) over Bonito's
        #   websocket → Julia `on(plus_value)` callback → insert_editor_below!
        #   → Bonito.dom_in_js → JS-side `Monaco.insert_editor_at_index` →
        #   the new wrapper appears in the DOM.
        # If any link in that chain breaks at narrow widths (e.g., the
        # plus icon hit area collapses to 0, the click stops propagating
        # due to a positioning bug, or the websocket message gets eaten
        # while the Bonito sub-session for the new cell initialises),
        # the wrapper count won't climb and we fail.
        n_before     = TH.dom_count(ctx, ".cell-editor-container")
        cells_before = length(ctx.book.cells)

        # Click the LAST visible `.new-cell-plus` so we insert at the
        # end of the document — easier to verify in viewport since
        # we don't have to scroll. The plus button is opacity:0 until
        # hover but still receives click events.
        clicked = TH.eval_js(ctx, """
            (() => {
                const els = document.querySelectorAll('.new-cell-plus');
                if (!els.length) return false;
                const el = els[els.length - 1];
                el.click();
                return true;
            })()
        """)
        record("clickable `.new-cell-plus` found", @TH.test_true (clicked === true))

        # Wait for the Julia side to insert + the new DOM wrapper to mount.
        target = n_before + 1
        ok = TH.wait_for(ctx, """
            document.querySelectorAll('.cell-editor-container').length === $target
        """; timeout = 10.0)
        record("DOM wrapper count rose by 1 after click", @TH.test_true ok)
        record("Julia book.cells rose by 1 after click",
               @TH.test_eq length(ctx.book.cells) (cells_before + 1))

        # The new cell must be reachable: its wrapper id matches the
        # newly assigned uuid (the ensure_cell_id! fix we made earlier),
        # and the wrapper must lie inside the current viewport (horiz).
        new_editor = ctx.book.cells[end]
        record("new cell got a non-zero uuid (the insert-id fix held)",
               @TH.test_true (new_editor.uuid != 0))
        # `new_editor.uuid` is an integer, so a `#42` CSS selector is
        # invalid (id selectors can't start with a digit without
        # escaping). Use getElementById which doesn't go through the
        # selector grammar.
        new_rect = TH.eval_js(ctx, """
            (() => {
                const el = document.getElementById("$(new_editor.uuid)");
                if (!el) return null;
                const r = el.getBoundingClientRect();
                return {left: r.left, right: r.right, w: r.width, h: r.height};
            })()
        """)
        if new_rect !== nothing
            record("new cell wrapper sits within the 420px viewport",
                   @TH.test_true (-25 <= new_rect["left"] && new_rect["right"] <= 420 + 25))
        end
        # Sanity: still no page-level horizontal overflow after the click.
        record("no horizontal overflow after click-to-insert",
               @TH.test_eq overflows_x(ctx) false)
    end

    TH.section("Landscape phone (800x420) — tablet by width, shallow height") do
        # Landscape phones hit the tablet breakpoint by width (800 < 768?
        # no, 800 > 768 — landed in the desktop band by width). Use 760
        # to land in tablet. The point of this section is to confirm
        # nothing breaks at a shallow height: cells-area must remain
        # scrollable with only 420px of viewport height.
        TH.set_window_size(ctx, 760, 420)
        sleep(0.3)
        rect = TH.dom_rect(ctx, ".book-cells-area")
        record("book-cells-area has positive height at 760x420",
               @TH.test_true (rect !== nothing && rect["h"] > 100))
        sh = TH.eval_js(ctx,
            "document.querySelector('.book-cells-area').scrollHeight")
        ch = TH.eval_js(ctx,
            "document.querySelector('.book-cells-area').clientHeight")
        record("content still overflows so the user can scroll",
               @TH.test_true (sh > ch + 50))
        record("no horizontal overflow at 760x420",
               @TH.test_eq overflows_x(ctx) false)
        TH.emit_screenshot(ctx; label = "rendering — landscape 760x420")
    end

    TH.section("Resize back to desktop restores layout") do
        TH.set_window_size(ctx, 1280, 900)
        sleep(0.3)
        record("the style button is back in the toolbar",
               @TH.test_true (visible_rect(ctx, ".small-button.edit-style") !== nothing))
        column = TH.dom_rect(ctx, ".book-cells")
        record("the cell column is capped and centered again",
               @TH.test_true (column !== nothing && column["w"] < 1100 && abs((column["left"] + column["right"]) / 2 - 640) < 15))
    end

    TH.section("Markdown still renders correctly after viewport churn") do
        # The markdown cells render via CommonMark to a tree of DOM
        # nodes. If anything in the resize cycle broke the runner state,
        # we'd see empty .cell-output divs. Check there's at least one
        # `<li>` and some output text from a Julia cell.
        n_li = TH.dom_count(ctx, "li")
        record("list items from markdown still rendered ($(n_li))",
               @TH.test_true (n_li >= 3))

        # Each julia cell with show_output=true should have a
        # .cell-output element after render.
        n_outputs = TH.dom_count(ctx, ".cell-output")
        record(".cell-output count >= 4 julia cells", @TH.test_true (n_outputs >= 4))

        # The wide table should be in the DOM as a real <table> with
        # at least 5 columns of headers.
        n_th = TH.dom_count(ctx, "th")
        record("table headers from wide-table fixture present ($(n_th))",
               @TH.test_true (n_th >= 5))
    end

    TH.section("No JS errors during full viewport cycle") do
        errs = TH.js_errors(ctx)
        # Same Bonito sub-session lifecycle race we document elsewhere —
        # resizing can fire a few during the device-emulation flip. We
        # only fail if it's clearly catastrophic.
        record("JS error count bounded ($(length(errs)) <= 5)",
               @TH.test_true (length(errs) <= 5))
    end

finally
    TH.report!("Rendering across breakpoints", results)
    TH.shutdown(ctx)
end
