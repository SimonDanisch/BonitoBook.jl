# A notebook layout with freely positionable cells.
# To use it for your own notebook, copy this file to `.<notebook name>-bbook/book.jl`.
module DraggableBooks

using BonitoBook, BonitoBook.Bonito

# Draggable Canvas Book - demonstrates freely positionable CellEditors

struct DraggableBook <: BonitoBook.AbstractBook
    book::BonitoBook.Book
end

function make_draggable_cell(cell_editor, initial_x::Int, initial_y::Int)
    # Create drag handle
    drag_handle = DOM.div(class="drag-handle")
    # Wrap the cell editor in a draggable container
    draggable_cell = DOM.div(
        drag_handle,
        cell_editor;
        class="draggable-cell",
        style=Styles(
            "left" => "$(initial_x)px",
            "top" => "$(initial_y)px"
        )
    )
    # Add drag behavior with JavaScript - only responds to drag handle
    drag_js = js"""
        (function() {
            const cell = $(draggable_cell);
            const handle = $(drag_handle);
            let isDragging = false;
            let startX, startY, initialX, initialY;

            function onMouseDown(e) {
                // Only allow dragging when clicking the drag handle
                if (e.target !== handle && !handle.contains(e.target)) return;

                isDragging = true;
                cell.classList.add('dragging');
                handle.classList.add('dragging');

                startX = e.clientX;
                startY = e.clientY;

                // Get current position more reliably
                const rect = cell.getBoundingClientRect();
                const containerRect = cell.parentElement.getBoundingClientRect();
                initialX = rect.left - containerRect.left;
                initialY = rect.top - containerRect.top;

                e.preventDefault();
                e.stopPropagation();
            }

            function onMouseMove(e) {
                if (!isDragging) return;

                const deltaX = e.clientX - startX;
                const deltaY = e.clientY - startY;

                const newX = Math.max(0, initialX + deltaX);
                const newY = Math.max(20, initialY + deltaY); // Ensure handle stays visible

                cell.style.left = newX + 'px';
                cell.style.top = newY + 'px';
            }

            function onMouseUp() {
                if (isDragging) {
                    isDragging = false;
                    cell.classList.remove('dragging');
                    handle.classList.remove('dragging');
                }
            }

            // Only attach mousedown to the handle
            handle.addEventListener('mousedown', onMouseDown);
            document.addEventListener('mousemove', onMouseMove);
            document.addEventListener('mouseup', onMouseUp);
        })();
    """

    return DOM.div(draggable_cell, drag_js)
end

function Bonito.jsrender(session::Session, canvas::DraggableBook)
    book = canvas.book
    # Create initial positions for cells in a rough grid
    cols = 2
    cell_width = 500
    cell_height = 500
    margin = 50

    draggable_cells = []
    for (i, cell) in enumerate(book.cells)
        row = div(i-1, cols)
        col = (i-1) % cols

        x = margin + col * (cell_width + margin)
        y = margin + row * (cell_height + margin)

        draggable_cell = make_draggable_cell(cell, x, y)
        push!(draggable_cells, draggable_cell)
    end

    # Canvas with grid background and draggable cells
    canvas_workspace = DOM.div(
        # Grid background
        DOM.div(class="canvas-grid"),
        # All draggable cells
        draggable_cells...;
        class="draggable-canvas"
    )
    elements = BonitoBook.standard_setup!(session, book)
    return Bonito.jsrender(session, DOM.div(elements, canvas_workspace))
end

# The style of the layout: the notebook's style and the CSS below
function BonitoBook.plugin_style(::DraggableBook, book::BonitoBook.Book; kwargs...)
    return Styles(BonitoBook.notebook_style(book; kwargs...), draggable_styles())
end

# The CSS of the draggable canvas
draggable_styles() = Styles(
    # Canvas workspace - full screen with absolute positioning
    CSS(
        ".draggable-canvas",
        "position" => "relative",
        "width" => "100vw",
        "height" => "100vh",
        "background-color" => "var(--bg-primary)",
        "overflow" => "hidden"
    ),

    # Draggable cell wrapper
    CSS(
        ".draggable-cell",
        "position" => "absolute",
        "z-index" => "10",
        "transition" => "box-shadow 0.2s ease",
        "border-radius" => "8px"
    ),

    # Drag handle for cells
    CSS(
        ".drag-handle",
        "position" => "absolute",
        "top" => "-15px",
        "left" => "50%",
        "transform" => "translateX(-50%)",
        "width" => "40px",
        "height" => "20px",
        "background-color" => "var(--accent-blue)",
        "border-radius" => "10px 10px 3px 3px",
        "cursor" => "grab",
        "display" => "flex",
        "align-items" => "center",
        "justify-content" => "center",
        "opacity" => "0.7",
        "transition" => "opacity 0.2s ease",
        "z-index" => "100"
    ),

    CSS(
        ".drag-handle:hover",
        "opacity" => "1",
        "cursor" => "grab"
    ),

    CSS(
        ".drag-handle:active, .drag-handle.dragging",
        "cursor" => "grabbing",
        "opacity" => "1"
    ),

    CSS(
        ".drag-handle::before",
        "content" => "\"⋮⋮\"",
        "color" => "white",
        "font-size" => "12px",
        "line-height" => "1",
        "letter-spacing" => "2px"
    ),

    # Draggable cell hover/active states
    CSS(
        ".draggable-cell:hover",
        "box-shadow" => "0 8px 25px rgba(0, 0, 0, 0.15)",
        "z-index" => "20"
    ),

    CSS(
        ".draggable-cell.dragging",
        "box-shadow" => "0 12px 35px rgba(0, 0, 0, 0.25)",
        "z-index" => "30",
        "cursor" => "grabbing"
    ),

    # Grid background for visual reference
    CSS(
        ".canvas-grid",
        "position" => "absolute",
        "top" => "0",
        "left" => "0",
        "width" => "100%",
        "height" => "100%",
        "opacity" => "0.1",
        "background-image" => "radial-gradient(circle, var(--border-primary) 1px, transparent 1px)",
        "background-size" => "20px 20px",
        "pointer-events" => "none",
        "z-index" => "1"
    ),

    # Cell editor overrides for canvas mode
    CSS(
        ".draggable-canvas .cell-editor-container",
        "position" => "relative",
        "max-width" => "none",
        "width" => "auto"
    ),
    CSS(
        "body",
        "margin" => "0px",
    ),
    CSS("pre",
        "margin-block" => "5px 0px",
        "font-family" => "'Consolas', 'Monaco', 'Courier New', monospace"
    ),
)

end

# `book.jl` evaluates to the plugin: a function that takes the book.
DraggableBooks.DraggableBook
