isdefined(Main, :TH) || include(joinpath(@__DIR__, "helpers.jl"))
using BonitoBook, WGLMakie

let
    results = Pair{String,Bool}[]
    check(label, passed) = push!(results, label => passed)
    plot_source = """
        let
            figure = Figure(size=(360, 250))
            axis = Axis(figure[1, 1])
            lines!(axis, 1:40, sin.((1:40) ./ 5))
            figure
        end
        """
    interactive_source = """
        begin
            using WGLMakie
            WGLMakie.activate!()
            release_figure = Figure(size=(420, 270))
            release_axis = Axis(release_figure[1, 1])
            release_slider = Bonito.Slider(1:10)
            release_y = map(n -> sin.((1:40) ./ n), release_slider.value)
            lines!(release_axis, 1:40, release_y)
            DOM.div(release_slider, release_figure)
        end
        """
    orbit_source = """
        begin
            orbit_figure = Figure(size=(360, 300))
            orbit_axis = Axis3(orbit_figure[1, 1])
            scatter!(orbit_axis, 1:8, sin.(1:8), cos.(1:8))
            orbit_figure
        end
        """
    body = "# Plots and cell lifecycle\n\n" * TH.julia_cell(interactive_source) *
           "\n" * TH.julia_cell(orbit_source) * repeat("\n" * TH.julia_cell(plot_source), 10)
    ctx = TH.open_book(TH.write_book(mktempdir(), "plot-lifecycle"; body))
    ns = ctx.book.runner.mod
    ready = """
        [...document.querySelectorAll('.cell-output canvas')]
            .filter(canvas => canvas.wglmakie_screen?.renderer &&
                !canvas.wglmakie_screen.renderer.getContext().isContextLost()).length
        """
    scroll_to(selector) = TH.eval_js(ctx,
        "document.querySelector($(repr(selector))).scrollIntoView({block:'center', behavior:'instant'}); true")
    cell_selector(cell) = "[id='$(cell.uuid)-container']"
    fresh_cell(previous) = TH.wait_for(ctx,
        "document.querySelectorAll('.cell-editor-container').length === $(previous + 1)";
        timeout = 15)
    try
        TH.click_mouse(ctx, ".run-all")
        initial = TH.wait_for(ctx, "$ready === 12"; timeout = 120)
        check("Twelve WGLMakie plot cells mount after Run all", initial)
        initial || error("Plot cells did not finish drawing")
        check("All twelve plots have varied pixels in their drawing buffers", TH.wait_for(ctx, """
            (() => {
                const sample = document.createElement('canvas');
                sample.width = sample.height = 48;
                const raster = sample.getContext('2d');
                return [...document.querySelectorAll('.cell-output canvas')].every(canvas => {
                    raster.clearRect(0, 0, 48, 48);
                    raster.drawImage(canvas, 0, 0, 48, 48);
                    const bytes = raster.getImageData(0, 0, 48, 48).data;
                    return bytes.some((byte, i) => byte !== bytes[i % 4]);
                });
            })()
            """))

        interactive = cell_selector(first(filter(cell -> cell.language == "julia", ctx.book.cells)))
        slider = interactive * " input[type=range]"
        scroll_to(slider)
        TH.click_mouse(ctx, TH.Input.Sel(slider; rel=(0.85, 0.5)))
        check("Real mouse input travels through the slider and updates plot data",
            TH.wait_for(ctx, "Number(document.querySelector($(repr(slider))).value) > 5") &&
            Base.invokelatest(() -> ns.release_slider.value[] > 5 &&
                ns.release_y[] == sin.((1:40) ./ ns.release_slider.value[])))

        canvas = interactive * " .cell-output canvas"
        scroll_to(canvas)
        previous_mouse = Base.invokelatest(() -> ns.release_axis.scene.events.mouseposition[])
        input = TH.input_context(ctx)
        x, y = TH.move_mouse(ctx, TH.Input.Sel(canvas; rel=(0.65, 0.55)))
        check("Mouse coordinates hit the plot canvas", TH.eval_js(ctx, """
            document.elementFromPoint($x, $y) === document.querySelector($(repr(canvas)))
            """) === true)
        mouse_arrived = timedwait(() -> Base.invokelatest(
            () -> ns.release_axis.scene.events.mouseposition[] != previous_mouse), 5) === :ok
        check("Makie receives the real mouse coordinates over the canvas", mouse_arrived)
        old_limits = Base.invokelatest(() -> ns.release_axis.finallimits[])
        TH.Input.send_input(input, "{type:'mouseWheel', x:$x, y:$y, deltaY:-140, deltaX:0}")
        check("Wheel input changes the WGLMakie axis limits",
            timedwait(() -> Base.invokelatest(() -> ns.release_axis.finallimits[] != old_limits), 10) === :ok)
        zoomed_limits = Base.invokelatest(() -> ns.release_axis.finallimits[])
        TH.Input.send_input(input, "{type:'mouseDown', x:$x, y:$y, button:'right', clickCount:1}")
        for offset in (15, 30, 45)
            TH.Input.send_input(input, "{type:'mouseMove', x:$(x + offset), y:$y, button:'right', modifiers:['rightButtonDown']}")
            sleep(0.06)
        end
        TH.Input.send_input(input, "{type:'mouseUp', x:$(x + 45), y:$y, button:'right', clickCount:1}")
        check("Right-button drag pans the axis",
            timedwait(() -> Base.invokelatest(() -> ns.release_axis.finallimits[] != zoomed_limits), 5) === :ok)
        TH.emit_screenshot(ctx; label="WGLMakie slider and zoom")

        orbit_canvas = cell_selector(filter(cell -> cell.language == "julia", ctx.book.cells)[2]) * " .cell-output canvas"
        scroll_to(orbit_canvas)
        x, y = TH.move_mouse(ctx, orbit_canvas)
        orientation() = Base.invokelatest(() -> (ns.orbit_axis.azimuth[], ns.orbit_axis.elevation[]))
        old_orientation = orientation()
        TH.Input.send_input(input, "{type:'mouseDown', x:$x, y:$y, button:'left', clickCount:1}")
        for offset in (15, 30, 45)
            TH.Input.send_input(input, "{type:'mouseMove', x:$(x + offset), y:$(y - offset), button:'left', modifiers:['leftButtonDown']}")
            sleep(0.06)
        end
        TH.Input.send_input(input, "{type:'mouseUp', x:$(x + 45), y:$(y - 45), button:'left', clickCount:1}")
        check("Left-button drag rotates a WGLMakie Axis3",
            timedwait(() -> orientation() != old_orientation, 5) === :ok)
        TH.emit_screenshot(ctx; label="WGLMakie 3D rotation")

        all_churned = true
        for iteration in 1:12
            cell = ctx.book.cells[end]
            selector = cell_selector(cell)
            scroll_to(selector)
            TH.move_mouse(ctx, selector)
            delete = selector * " button[title='Delete cell']"
            TH.wait_for(ctx, """
                getComputedStyle(document.querySelector($(repr(delete))).parentElement).pointerEvents === 'auto'
                """) || error("Delete control did not appear on hover")
            TH.eval_js(ctx, """
                window.removedPlotScreen = document.querySelector($(repr(selector * " .cell-output canvas"))).wglmakie_screen;
                true
                """)
            TH.click_mouse(ctx, delete)
            TH.wait_for(ctx, "$ready === 11"; timeout=15) || error("Plot did not unmount")
            TH.wait_for(ctx, "window.removedPlotScreen.renderer === undefined"; timeout=10) ||
                error("WGLMakie kept the renderer of the deleted cell in cycle $iteration")

            preceding = ctx.book.cells[end]
            plus = "[id='$(preceding.uuid)'] + .new-cell-menu .new-cell-plus"
            scroll_to(plus)
            previous = length(ctx.book.cells)
            TH.click_mouse(ctx, plus)
            fresh_cell(previous) || error("Add-cell control did not insert a cell")
            replacement = cell_selector(ctx.book.cells[end])
            editor = replacement * " .monaco-editor"
            TH.wait_for(ctx, "document.querySelector($(repr(editor))) !== null"; timeout=15) ||
                error("Monaco did not mount")
            scroll_to(editor)
            TH.click_mouse(ctx, TH.Input.Sel(editor; rel=(0.25, 0.45)))
            TH.wait_for(ctx, """
                Boolean(document.activeElement?.closest($(repr(editor))))
                """) || error("The new editor did not receive focus in cycle $iteration")
            TH.insert_text(ctx, plot_source)
            TH.wait_for(ctx, """
                document.querySelector($(repr(replacement * " .monaco-editor-div")))?._editor_instance
                    .then(editor => editor.getValue().includes('lines!(axis,'))
                """) || error("The new editor did not receive the plot source in cycle $iteration")
            TH.keyboard(ctx, "Enter"; modifiers=["shift"])
            all_churned &= TH.wait_for(ctx, "$ready === 12"; timeout=30)
            if !all_churned
                output = TH.dom_text(ctx, replacement * " .cell-output")
                active = TH.eval_js(ctx, ready)
                error("Replacement plot did not draw in cycle $iteration. Active plots: $active. Output: $(repr(output)). Browser errors: $(TH.js_errors(ctx))")
            end
        end
        check("Twelve plot cells survive twelve mouse-delete and keyboard-run cycles", all_churned)
        check("No browser errors during plot interaction and churn", isempty(TH.js_errors(ctx)))
        TH.emit_screenshot(ctx; label="WGLMakie after plot-cell churn")
    finally
        TH.report!("WGLMakie plot lifecycle", results)
        TH.shutdown(ctx)
    end
end
