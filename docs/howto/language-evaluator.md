# Add a language evaluator

BonitoBook runs Julia cells with `JuliaEval`. Additional languages can supply a `LanguageEval` implementation from a BonitoBook package extension. Python uses this mechanism through [PythonCall.jl](https://github.com/JuliaPy/PythonCall.jl) and [CondaPkg.jl](https://github.com/JuliaPy/CondaPkg.jl).

## Implement evaluation

Define an evaluator type, specialize `BonitoBook.eval_code`, and provide a zero-argument `get_language_evaluator()` in the extension module. The evaluator can hold state between cells.

```julia
using BonitoBook

struct TextEval <: BonitoBook.LanguageEval end

function BonitoBook.eval_code(::TextEval, mod::Module, file::String, line::Int, source::String)
    return uppercase(source)
end

get_language_evaluator() = TextEval()

BonitoBook.eval_code(get_language_evaluator(), Main, "notes.md", 1, "hello")
```

Return the value to display. Use `mod` if you need to expose values to subsequent Julia cells in the same notebook. Let errors propagate so BonitoBook can report them in the cell.

## Connect a runtime extension

1. Place the implementation in `ext/BonitoBookYourRuntimeExt.jl` in BonitoBook. Declare its runtime in `[weakdeps]` and add the extension under `[extensions]` in `Project.toml`.
2. Add the language to `ALL_LANGUAGES` in `src/BonitoBook.jl`. Set `always_available = false` and `extension_module = :BonitoBookYourRuntimeExt`.
3. Load the runtime before opening the notebook. `get_language_evaluators()` picks up the loaded extension when it sets up a notebook runner.

See the [Python extension](https://github.com/SimonDanisch/BonitoBook.jl/blob/main/ext/BonitoBookPythonCallExt.jl) for an example that keeps interpreter state, transfers variables, and renders Python results.
