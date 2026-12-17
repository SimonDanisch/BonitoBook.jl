module BonitoBookPythonCallExt

using BonitoBook
using PythonCall
using CondaPkg
using Bonito

"""
    PythonEval <: LanguageEval

Python code evaluator using PythonCall.
"""
mutable struct PythonEval <: BonitoBook.LanguageEval
    globals::Py
    locals::Py
    eval_function::Base.RefValue{Union{Py, Nothing}}

    function PythonEval()
        task = BonitoBook.spawnat(1) do
            return new(PythonCall.pydict(), PythonCall.pydict(), Base.RefValue{Union{Py, Nothing}}(nothing))

        end
        return fetch(task)
    end
end

"""
    get_python_eval_function(evaluator::PythonEval)

Get or create the Python evaluation function.
"""
function get_python_eval_function(evaluator::PythonEval)
    if isnothing(evaluator.eval_function[])
        pyexec(
            """
            import ast
            import textwrap

            def eval_python_code(source, globals_dict, locals_dict):
                tree = ast.parse(source, mode="exec")
                body = tree.body
                n = len(body)
                if n == 0:
                    return None

                exprs = body[:-1]
                last_stmt = body[-1]

                if exprs:
                    init_code = textwrap.dedent("\\n".join(ast.unparse(stmt) for stmt in exprs))
                    exec(init_code, globals_dict, locals_dict)

                if isinstance(last_stmt, ast.Expr):
                    tail_expr = ast.unparse(last_stmt.value)
                    return eval(tail_expr, globals_dict, locals_dict)
                else:
                    full_code = textwrap.dedent(source)
                    exec(full_code, globals_dict, locals_dict)
                    return None
            """, Main
        )
        evaluator.eval_function[] = pyeval("eval_python_code", Main)
    end
    return evaluator.eval_function[]
end

"""
    transfer_python_vars(python_dict::Py, julia_module, var_type::String)

Expose public Python names in the Julia notebook without overwriting existing
Julia bindings. Convert individual values using PythonCall's default conversion.
"""
function transfer_python_vars(python_dict::Py, julia_module, var_type::String)
    for key in python_dict
        key_str = pyconvert(String, key)
        if !startswith(key_str, "_")  # Skip private variables
            julia_symbol = Symbol(key_str)
            if !hasproperty(julia_module, julia_symbol)
                try
                    value = pyconvert(Any, python_dict[key])
                    @eval julia_module $julia_symbol = $value
                catch e
                    @warn "Could not transfer Python $var_type variable $key_str to Julia: " e
                end
            end
        end
    end
    return
end

function render_python(value)
    mime = Bonito.richest_mime(value)
    # This is not ideal, but we need a session for rendering
    # It should be fine (besides performance), since the session should be unused for python values!
    # If someone would overwrite jsrender(session::Session, p::PyObject), this could break though...
    # This shouldnt be done and rather be overloaded for the converted Julia type.
    session = Bonito.Session()
    return Bonito.render_mime(session, mime, value)
end

"""
    eval_code(evaluator::PythonEval, mod::Module, file::String, line::Int, source::String)

Evaluate Python code using PythonCall.
"""
function BonitoBook.eval_code(evaluator::PythonEval, mod::Module, ::String, ::Int, source::String)
    if startswith(source, "]add ")
        # Special handling for conda package installation
        packages = split(replace(source, "]add " => ""), " ")
        CondaPkg.add(packages)
        return nothing
    else
        eval_py = get_python_eval_function(evaluator)
        result = eval_py(source, evaluator.globals, evaluator.locals)
        transfer_python_vars(evaluator.globals, mod, "global")
        transfer_python_vars(evaluator.locals, mod, "local")
        # We need to render the result immediately, to not pass around the python obbject
        # Which can easily segfault if rendered on a different thread, or for whatever other reason
        # PythonCall segfaults
        return render_python(result)
    end
end

"""
Get language evaluator for Python when this extension is loaded.
"""
function get_language_evaluator()
    return PythonEval()
end

end # module BonitoBookPythonCallExt
