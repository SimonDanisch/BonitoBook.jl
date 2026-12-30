"""
    LogEntry(cell_id, html, time)

One chunk of attributed console output. `cell_id` is the book cell
that owned the stdout/stderr write at the moment the chunk was
emitted (`0` for global / out-of-task writes). `html` is the
ANSI-converted HTML string the cell's logging pipeline produces.
`time` is a wall-clock timestamp from `time()`, used purely for
display.
"""
struct LogEntry
    cell_id::Int
    html::String
    time::Float64
end

"""
    ConsoleLog(; byte_cap = 1_048_576)

The attributed console history of a notebook: one `LogEntry` per chunk of output. It holds
at most `byte_cap` bytes of HTML and drops the oldest entries beyond that, so that a long
session with much output does not grow without bound. 1 MB is about 10k lines.

Several tasks on different threads append to it: the reader of the host's output and, for a
notebook that runs in its own process, the relay of that process's output. Every access
therefore holds `lock`, also while the listeners of `entries` run.

`push!(log, entry)` appends, `empty!(log)` clears, and `log[]` is a copy of the entries.
"""
struct ConsoleLog
    lock::ReentrantLock
    entries::Observable{Vector{LogEntry}}
    byte_cap::Int
end

ConsoleLog(; byte_cap = 1_048_576) = ConsoleLog(ReentrantLock(), Observable(LogEntry[]), byte_cap)

Base.getindex(log::ConsoleLog) = lock(() -> copy(log.entries[]), log.lock)

function Base.push!(log::ConsoleLog, entry::LogEntry)
    lock(log.lock) do
        entries = log.entries[]
        push!(entries, entry)
        total = sum(logged -> sizeof(logged.html), entries)
        while total > log.byte_cap && length(entries) > 1
            total -= sizeof(popfirst!(entries).html)
        end
        # notifies once, so that a widget renders the trimmed list
        notify(log.entries)
    end
    return log
end

function Base.empty!(log::ConsoleLog)
    lock(log.lock) do
        empty!(log.entries[])
        notify(log.entries)
    end
    return log
end

"""
    LoggingWidget

A widget for displaying formatted logging output with ANSI color support.
Wraps Bonito's TerminalOutput for streaming log display.

# Fields
- `logging::Observable{String}`: Input channel - receives pre-converted HTML chunks
- `output::TerminalOutput`: The underlying terminal output widget
- `direction::String`: Show/hide direction ("horizontal" or "vertical")
"""
struct LoggingWidget
    logging::Observable{String}
    output::TerminalOutput
    direction::String
end

"""
    LoggingWidget(; direction="horizontal")

Create a new logging widget with empty initial state.
"""
function LoggingWidget(; direction="horizontal")
    logging = Observable("")
    output = TerminalOutput(; style=Styles("min-height" => "100px"))
    on(logging) do str
        if !isempty(str)
            append_html!(output, str)
        end
    end
    return LoggingWidget(logging, output, direction)
end

"""
    clear_logging!(widget::LoggingWidget)

Clear all logging content from the widget.
"""
function clear_logging!(widget::LoggingWidget)
    empty!(widget.output)
end

function Bonito.jsrender(session::Session, widget::LoggingWidget)
    return Bonito.jsrender(session, DOM.div(
        widget.output;
        class="logging-widget"
    ))
end

"""
    ConsoleLogWidget(console_log)

Renders a book's `ConsoleLog` (the attributed console history
populated by the runner regardless of `logging_mode`) as a
chronological list, with each entry prefixed by its cell id so
the user can tell which cell produced which output.

The widget re-renders when new entries arrive, and scrolls to the
bottom so the newest output is in view.
"""
struct ConsoleLogWidget
    console_log::ConsoleLog
end

function format_entry(entry::LogEntry)
    label = entry.cell_id == 0 ? "·" : string("cell ", entry.cell_id)
    # `entry.html` is already ANSI-converted; wrap it in a row that
    # carries the cell-id badge for attribution. We use raw HTML
    # interpolation here because `entry.html` is trusted output from
    # our own ANSI-to-HTML pipeline. `HTML` rather than
    # `Bonito.DontEscape`: the entries are re-rendered through a live
    # session, which serializes them with MsgPack, and Bonito 5.3 has
    # a MsgPack mapping for `HTML{String}` only.
    return DOM.div(
        DOM.span(label; class = "console-cell-id"),
        HTML(entry.html);
        class = "console-entry",
    )
end

function Bonito.jsrender(session::Session, widget::ConsoleLogWidget)
    # `map` over the entries so the rendered list refreshes when an entry
    # is appended. The mapped output is a DOM tree (serialisable), so we
    # don't need a msgpack mapping for `LogEntry` and can keep that type
    # as a plain Julia struct. The first list is built under the lock, like
    # the later ones, so that no entry is appended while it is read.
    log = widget.console_log
    rendered = lock(log.lock) do
        map(log.entries) do entries
            DOM.div([format_entry(entry) for entry in entries]; class = "console-entries")
        end
    end
    container = DOM.div(rendered; class = "console-log-widget")
    # Auto-scroll to bottom on new content. We can't watch the
    # entries from JS (`LogEntry` isn't MsgPack-able
    # and there's no reason to ship the raw struct to the client when
    # the server already rendered the list). A MutationObserver on
    # the `.console-entries` subtree handles it cleanly.
    scroll_to_bottom = js"""
        const root = $(container);
        const scroll = () => {
            const sc = root.querySelector('.console-entries');
            if (sc) sc.scrollTop = sc.scrollHeight;
        };
        const observer = new MutationObserver(
            () => requestAnimationFrame(scroll));
        observer.observe(root, { childList: true, subtree: true });
        requestAnimationFrame(scroll);
    """
    return Bonito.jsrender(session, DOM.div(container, scroll_to_bottom))
end
