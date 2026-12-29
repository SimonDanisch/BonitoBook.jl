# A notebook layout with freely positionable cells.
# To use it for your own notebook, copy this file to `.<notebook name>-bbook/book.jl`.
module DraggableBooks

using BonitoBook, BonitoBook.Bonito

# Shows the cells of a notebook as cards on a canvas, where they can be dragged around
struct DraggableBook <: BonitoBook.AbstractBook
    book::BonitoBook.Book
end

# A cell with a handle to drag it by. The cell keeps its place in the layout of
# the canvas and is shown as far from it as it was dragged.
function draggable_cell(cell)
    handle = DOM.div(class="canvas-handle")
    # Text spans the canvas, code with its output is a card
    kind = cell.language == "markdown" ? "canvas-text" : "canvas-card"
    drag_js = js"""
        (function() {
            const handle = $(handle);
            const cell = handle.parentElement;
            // How far the cell is dragged from its place in the layout
            let moved = {x: 0, y: 0};
            // Where the pointer took hold of the cell, less `moved`
            let grabbed = null;

            // The canvas reaches below its lowest cell
            function fit_canvas(canvas) {
                const cells = Array.from(canvas.querySelectorAll('.draggable-cell'));
                const lowest = Math.max(...cells.map((c) => c.getBoundingClientRect().bottom));
                canvas.style.setProperty('--lowest-cell', (lowest - canvas.getBoundingClientRect().top) + 'px');
            }

            handle.addEventListener('pointerdown', (e) => {
                grabbed = {x: e.clientX - moved.x, y: e.clientY - moved.y};
                handle.setPointerCapture(e.pointerId);
                cell.classList.add('moving');
                e.preventDefault();
            });

            handle.addEventListener('pointermove', (e) => {
                if (!grabbed) return;
                const canvas = cell.closest('.draggable-canvas');
                // The cell stays between the left and the right edge of the canvas and below its upper edge
                const left = cell.offsetLeft - moved.x;
                const top = cell.offsetTop - moved.y;
                const right = Math.max(0, canvas.clientWidth - left - cell.offsetWidth);
                moved = {
                    x: Math.max(-left, Math.min(e.clientX - grabbed.x, right)),
                    y: Math.max(handle.offsetHeight - top, e.clientY - grabbed.y),
                };
                cell.style.left = moved.x + 'px';
                cell.style.top = moved.y + 'px';
                fit_canvas(canvas);
            });

            function release() {
                grabbed = null;
                cell.classList.remove('moving');
            }
            handle.addEventListener('pointerup', release);
            handle.addEventListener('pointercancel', release);
        })();
    """
    return DOM.div(handle, cell, drag_js; class="draggable-cell $kind")
end

function Bonito.jsrender(session::Session, canvas::DraggableBook)
    book = canvas.book
    workspace = DOM.div(map(draggable_cell, book.cells)...; class="draggable-canvas")
    elements = BonitoBook.standard_setup!(session, book)
    return Bonito.jsrender(session, DOM.div(elements, workspace))
end

# The style of the layout: the notebook's style and the CSS below
function BonitoBook.plugin_style(::DraggableBook, book::BonitoBook.Book; kwargs...)
    return Styles(BonitoBook.notebook_style(book; kwargs...), draggable_styles())
end

# The CSS of the draggable canvas
draggable_styles() = Styles(
    # The cells flow in rows, in one column on a narrow screen. The canvas is as
    # high as they need, also after they were dragged (`--lowest-cell`), and
    # fills the window unless the hosting page sets `--canvas-height`.
    CSS(
        ".draggable-canvas",
        "--canvas-padding" => "clamp(1rem, 3vw, 2.5rem)",
        "position" => "relative",
        "display" => "flex",
        "flex-wrap" => "wrap",
        # rows are as high as their cells, also on a canvas that is higher
        "align-items" => "flex-start",
        "align-content" => "flex-start",
        "gap" => "3rem 2rem",
        # room for the handles of the first row
        "padding" => "calc(var(--canvas-padding) + 1rem) var(--canvas-padding) var(--canvas-padding)",
        "min-height" => "max(var(--canvas-height, 100vh), calc(var(--lowest-cell, 0px) + var(--canvas-padding)))",
        "background-color" => "var(--bg-primary)",
        # a grid of dots to see the canvas by
        "background-image" => "radial-gradient(circle, var(--border-secondary) 1px, transparent 1px)",
        "background-size" => "20px 20px"
    ),

    # A cell on the canvas. Its background covers the dots.
    CSS(
        ".draggable-cell",
        "position" => "relative",
        "z-index" => "10",
        "max-width" => "100%",
        "padding" => "0.5rem",
        "border-radius" => "8px",
        "background-color" => "var(--bg-primary)",
        "box-shadow" => "0 0 0 1px var(--border-primary)",
        "transition" => "box-shadow 0.2s ease"
    ),
    CSS(".canvas-card", "width" => "31rem"),
    CSS(".canvas-text", "width" => "100%"),
    CSS(
        ".draggable-cell:hover",
        "box-shadow" => "0 0 0 1px var(--border-primary), var(--shadow-soft)",
        "z-index" => "20"
    ),
    CSS(
        ".draggable-cell.moving",
        "box-shadow" => "0 0 0 1px var(--border-primary), 0 12px 35px var(--shadow-color-soft)",
        "z-index" => "30"
    ),

    # The handle a cell is dragged by, above the cell
    CSS(
        ".canvas-handle",
        "position" => "absolute",
        "top" => "-15px",
        "left" => "50%",
        "transform" => "translateX(-50%)",
        "width" => "40px",
        "height" => "20px",
        "background-color" => "var(--accent-blue)",
        "border-radius" => "10px 10px 3px 3px",
        "cursor" => "grab",
        # a finger on the handle drags the cell and does not scroll the page
        "touch-action" => "none",
        "display" => "flex",
        "align-items" => "center",
        "justify-content" => "center",
        "opacity" => "0.7",
        "transition" => "opacity 0.2s ease",
        "z-index" => "100"
    ),
    CSS(".canvas-handle:hover", "opacity" => "1"),
    CSS(
        ".moving .canvas-handle",
        "cursor" => "grabbing",
        "opacity" => "1"
    ),
    CSS(
        ".canvas-handle::before",
        "content" => "\"⋮⋮\"",
        "color" => "var(--bg-primary)",
        "font-size" => "12px",
        "line-height" => "1",
        "letter-spacing" => "2px"
    ),
)

end

# `book.jl` evaluates to the plugin: a function that takes the book.
DraggableBooks.DraggableBook
