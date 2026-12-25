module BonitoBookPlutoDependencyExplorerExt

import BonitoBook
import PlutoDependencyExplorer as PDE

struct DependencyCell <: PDE.AbstractCell
    id::Int
    source::String
end

function __init__()
    BonitoBook.register_run_mode!(:dependency_order, "Dependency order")
end

function include_prerequisites!(selected, topology, cell)
    for parent in PDE.where_assigned(topology, topology.nodes[cell].references)
        parent in selected && continue
        push!(selected, parent)
        include_prerequisites!(selected, topology, parent)
    end
    return nothing
end

function BonitoBook.run_plan(::Val{:dependency_order}, book, editors)
    by_id = Dict(cell.uuid => cell.editor for cell in book.cells if cell.language == "julia")
    cells = [DependencyCell(cell.uuid, cell.editor.source[]) for cell in book.cells if cell.language == "julia"]
    topology = PDE.updated_topology(PDE.NotebookTopology{DependencyCell}(), cells, cells;
        get_code_str=cell -> cell.source, get_code_expr=cell -> Meta.parseall(cell.source))
    roots = Set(editor.cell_id[] for editor in editors if editor.language == "julia")
    downstream = PDE.topological_order(topology, [cell for cell in cells if cell.id in roots])
    for err in values(downstream.errable)
        throw(err)
    end
    selected = Set(downstream.runnable)
    # Include imports since syntax alone cannot resolve names brought in by using.
    for cell in cells
        imports = topology.codes[cell].module_usings_imports
        isempty(imports.usings) && isempty(imports.imports) && continue
        isempty(roots) || push!(selected, cell)
    end
    for cell in collect(selected)
        include_prerequisites!(selected, topology, cell)
    end
    ordered = PDE.topological_order(topology, cells)
    for (cell, err) in ordered.errable
        cell in selected && throw(err)
    end
    plan = BonitoBook.EvalEditor[by_id[cell.id] for cell in ordered.runnable if cell in selected]
    append!(plan, (editor for editor in editors if editor.language != "julia"))
    return plan
end

end
