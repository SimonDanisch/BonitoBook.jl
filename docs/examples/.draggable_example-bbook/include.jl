# Loaded into the notebook before its cells run: what the cells of this notebook use.

# Drawing widget using Fabric.js for simple shapes
const FabricJS = Asset("https://cdnjs.cloudflare.com/ajax/libs/fabric.js/5.3.0/fabric.min.js")

# Drawing widget component
struct DrawingWidget
    width::Int
    height::Int

    function DrawingWidget(width::Int=400, height::Int=300)
        new(width, height)
    end
end

function Bonito.jsrender(session::Session, widget::DrawingWidget)
    canvas_elem = DOM.canvas(
        width=widget.width,
        height=widget.height,
    )

    rect_button = DOM.button("Rectangle",
        class="bonitobook-button",
        style=Styles("margin-right" => "8px")
    )

    circle_button = DOM.button("Circle",
        class="bonitobook-button",
        style=Styles("margin-right" => "8px")
    )

    line_button = DOM.button("Line",
        class="bonitobook-button",
        style=Styles("margin-right" => "8px")
    )

    controls = DOM.div(
        rect_button, circle_button, line_button;
        style=Styles("margin-bottom" => "12px")
    )

    # JavaScript to initialize Fabric.js canvas
    init_js = js"""
        // Wait for Fabric.js to load and be available globally
        function initFabricCanvas() {
            if (typeof fabric === 'undefined') {
                console.log('Waiting for Fabric.js to load...');
                setTimeout(initFabricCanvas, 100);
                return;
            }
            console.log('Fabric.js loaded successfully');
            const canv_elem = $(canvas_elem);
            const canvas = new fabric.Canvas(canv_elem);
            canvas.setWidth($(widget.width));
            canvas.setHeight($(widget.height));

            // Get button references
            const rect_btn = $(rect_button);
            const circle_btn = $(circle_button);
            const line_btn = $(line_button);

            // Add shapes using simple button clicks
            function add_rectangle() {
                const rect = new fabric.Rect({
                    left: 100,
                    top: 100,
                    fill: 'red',
                    width: 20,
                    height: 20
                });
                canvas.add(rect);
            }

            function add_circle() {
                const circle = new fabric.Circle({
                    left: 50,
                    top: 50,
                    radius: 50,
                    fill: 'rgba(46, 204, 113, 0.3)',
                    stroke: '#2ecc71',
                    strokeWidth: 2
                });
                canvas.add(circle);
            }

            function add_line() {
                const line = new fabric.Line([50, 50, 150, 150], {
                    stroke: '#e74c3c',
                    strokeWidth: 2
                });
                canvas.add(line);
                canvas.setActiveObject(line);
                canvas.requestRenderAll();
            }
            // Register event listeners
            rect_btn.addEventListener('click', add_rectangle);
            circle_btn.addEventListener('click', add_circle);
            line_btn.addEventListener('click', add_line);
        }

        // Start initialization
        initFabricCanvas();
    """

    return Bonito.jsrender(session, DOM.div(
        FabricJS,
        DOM.div(
            DOM.h4("Drawing Canvas", style=Styles("color" => "var(--text-primary)", "margin-bottom" => "12px")),
            controls,
            canvas_elem,
            init_js,
            style=Styles("padding" => "16px", "border" => "1px solid var(--border-primary)", "border-radius" => "8px", "background-color" => "var(--bg-primary)")
        )
    ))
end
