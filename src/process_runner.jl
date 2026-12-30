import Malt

struct NotebookKernel
    worker::Malt.Worker
    proxy::Bonito.HostProxy
end

mutable struct ProcessExecution
    mode::Observable{Symbol}
    status::Observable{String}
    kernel::Union{NotebookKernel,Nothing}
    starting::Union{Task,Nothing}
    generation::UInt
    # Set once the notebook has a page. The separate process needs the page to show
    # the outputs of the cells, so cells that are queued before wait for it.
    page::Base.Event
end

function ProcessExecution(mode)
    mode in (:inprocess, :subprocess) ||
        throw(ArgumentError("execution must be :inprocess or :subprocess"))
    return ProcessExecution(Observable(mode), Observable(""), nothing, nothing, UInt(0), Base.Event())
end

struct WorkerWorkspace
    mod::Module
    evaluators::Dict{String,LanguageEval}
    bridge::Bonito.WorkerProxy
    active::Base.RefValue{Union{Task,Nothing}}
    log::Channel{LogEntry}
    cell_id::Base.RefValue{Int}
end

# One workspace in the notebook's dedicated worker process.
const WORKER_WORKSPACE = Ref{WorkerWorkspace}()

function initialize_workspace!(file, folder, address, prefix, compression)
    mod = Module(gensym("BonitoBook"))
    setup_workspace!(mod, file, folder)
    ready = Channel{Nothing}(1)
    logs = Channel{LogEntry}(Inf)
    cell_id = Ref(0)
    sink = Observable("")
    on(sink) do chunk
        isempty(chunk) || put!(logs, LogEntry(cell_id[], chunk, time()))
    end
    redirect_all_to_channel()[] = sink
    bridge_task = @async try
        Bonito.serve_proxy(address, prefix, compression) do bridge
            WORKER_WORKSPACE[] = WorkerWorkspace(mod, get_language_evaluators(), bridge,
                Ref{Union{Task,Nothing}}(nothing), logs, cell_id)
            put!(ready, nothing)
        end
    finally
        close(ready)
        close(logs)
    end
    try
        take!(ready)
    catch
        wait(bridge_task)
        rethrow()
    end
    return nothing
end

# The frames of an error down to the code of the cell, without the frames of
# the evaluation around it
function cell_backtrace(backtrace)
    frames = stacktrace(backtrace)
    cell = findlast(frame -> frame.func === Symbol("top-level scope"), frames)
    return isnothing(cell) ? frames : frames[1:cell]
end

function evaluate_remote_cell!(source, language, cell_id)
    workspace = WORKER_WORKSPACE[]
    workspace.cell_id[] = cell_id
    task = spawnat(1) do
        try
            evaluator = language_evaluator(workspace.evaluators, language)
            value = Base.invokelatest(eval_code, evaluator, workspace.mod, "", 1, source)
            value === nothing && return (id=nothing, error=nothing)
            id = string(uuid4())
            Bonito.register_app!(workspace.bridge, id, App(() -> book_display(value)))
            return (id=id, error=nothing)
        catch err
            return (id=nothing, error=sprint(showerror, err, cell_backtrace(catch_backtrace())))
        end
    end
    workspace.active[] = task
    try
        return fetch(task)
    finally
        workspace.active[] = nothing
    end
end

function remote_log_batch()
    log = WORKER_WORKSPACE[].log
    result = LogEntry[take!(log)]
    while isready(log)
        push!(result, take!(log))
    end
    return result
end

function interrupt_worker_cell!()
    return fetch(spawnat(1) do
        interrupt_task!(WORKER_WORKSPACE[].active[])
    end)
end

workspace_completions(text) = get_completions(text, lastindex(text), WORKER_WORKSPACE[].mod)

function notebook_completions(runner, text)
    process = runner.process
    process.mode[] === :subprocess || return get_completions(text, lastindex(text), runner.mod)
    kernel = process.kernel
    if kernel === nothing || process.starting !== nothing || runner.active_cell[] !== nothing
        return []
    end
    return Malt.remote_call_fetch(Base.invokelatest, kernel.worker, workspace_completions, text)
end

function stop_worker!(worker::Malt.Worker)
    try
        Malt.stop(worker; exit_timeout=0.5, term_timeout=0.5)
    catch
        if Malt.isrunning(worker)
            kill(worker.proc, Base.SIGKILL)
            wait(worker.proc)
        end
    end
    return nothing
end

function Base.close(kernel::NotebookKernel)
    try
        stop_worker!(kernel.worker)
    finally
        close(kernel.proxy)
    end
    return nothing
end

function notebook_worker_packages()
    # Enable the same optional language integrations in the worker.
    return [
        pkgid for (pkgid, _) in Base.loaded_modules
        if pkgid.name in ("CondaPkg", "PythonCall", "Makie", "AlgebraOfGraphics")
    ]
end

function relay_worker_logs!(book, kernel)
    process = book.runner.process
    try
        while process.kernel === kernel
            logs = Malt.remote_call_fetch(Base.invokelatest, kernel.worker, remote_log_batch)
            process.kernel === kernel || break
            for entry in logs
                index = findfirst(cell -> cell.uuid == entry.cell_id, book.cells)
                if !isnothing(index)
                    book.cells[index].editor.logging[] = entry.html
                elseif entry.cell_id == 0
                    book.runner.global_logger[] = entry.html
                end
                push_console!(book.console_log, entry)
            end
        end
    catch err
        if process.kernel === kernel && Malt.isrunning(kernel.worker)
            @warn "Could not read the notebook worker's output" exception=(err, catch_backtrace())
        end
    end
    return nothing
end

function launch_kernel!(book, generation)
    process = book.runner.process
    session = book.session
    session isa Session || error(
        "The cells of this notebook run in a separate Julia process, which starts when the page of the notebook opens. " *
        "To run them before, for example in a plugin, call `BonitoBook.run_all!(book)`: it runs them as soon as the page is open."
    )
    proxy = Bonito.listen_proxy(session)
    project = dirname(Base.active_project())
    worker = try
        Malt.Worker(exeflags=["--project=$project", "--startup-file=no"])
    catch
        close(proxy)
        rethrow()
    end
    kernel = NotebookKernel(worker, proxy)
    if generation != process.generation
        close(kernel)
        return nothing
    end
    process.kernel = kernel
    try
        packages = notebook_worker_packages()
        Malt.remote_eval_wait(Main, worker, :(using BonitoBook))
        Malt.remote_eval_wait(Main, worker, :(foreach(Base.require, $packages)))
        Malt.remote_call_fetch(Base.invokelatest, worker, initialize_workspace!, book.file, book.folder,
                               proxy.address, proxy.prefix, proxy.compression)
        process.kernel === kernel || return nothing
        process.status[] = "Julia process ready"
        @async relay_worker_logs!(book, kernel)
        return kernel
    catch
        if process.kernel === kernel
            process.kernel = nothing
            close(kernel)
        end
        rethrow()
    end
end

function notebook_kernel!(book, generation)
    process = book.runner.process
    generation == process.generation || return nothing
    if process.starting === nothing
        if process.kernel !== nothing
            Malt.isrunning(process.kernel.worker) && return process.kernel
            close(process.kernel)
            process.kernel = nothing
        end
        process.status[] = "Starting Julia process…"
        process.starting = @async launch_kernel!(book, generation)
    end
    task = process.starting
    try
        return fetch(task)
    finally
        process.starting === task && (process.starting = nothing)
    end
end

function detach_kernel!(runner)
    process = runner.process
    process.generation += 1
    kernel = process.kernel
    process.kernel = nothing
    process.starting = nothing
    process.status[] = "Julia process stopped"
    return kernel
end

# What a cell shows for an error of the request: the error of a failed task, not the task
request_error(err::TaskFailedException) = request_error(current_exceptions(err.task)[end].exception)
request_error(err) = err

function run_remote!(book, task::RunnerTask)
    process = book.runner.process
    generation = task.generation
    try
        kernel = notebook_kernel!(book, generation)
        kernel === nothing && return
        response = Malt.remote_call_fetch(Base.invokelatest, kernel.worker, evaluate_remote_cell!,
                                          task.source, task.language, task.cell_id)
        output = response.id === nothing ? nothing : Bonito.RemoteAppRef(kernel.proxy, response.id)
        cell = findfirst(c -> c.uuid == task.cell_id, book.cells)
        valid = generation == process.generation && cell !== nothing &&
                book.cells[cell].editor.output === task.result
        if !valid
            output === nothing || Bonito.release_remote_app!(output)
        elseif response.error !== nothing
            task.result[] = DOM.pre(response.error; class="cell-error")
        else
            task.result[] = output
        end
    catch err
        if generation == process.generation
            task.result[] = DOM.pre(sprint(showerror, request_error(err)); class="cell-error")
            process.status[] = "Julia process request failed"
        end
    end
    return nothing
end
