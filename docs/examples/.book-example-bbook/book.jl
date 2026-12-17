module RealBooks

using BonitoBook, Bonito, Markdown

"""
    RealBook

Wrap a notebook in a reading layout with a table of contents and an optional
author credit. The table of contents links to headings in Markdown cells.
"""
struct RealBook <: BonitoBook.AbstractBook
    book::BonitoBook.Book
    title::String
    author::String
    toc_enabled::Bool
end


function RealBook(
    book::BonitoBook.Book;
    title::String = "",
    author::String = "",
    toc_enabled::Bool = true,
)
    for cell in book.cells
        BonitoBook.run_sync!(cell.editor)
    end
    return RealBook(
        book,
        title,
        author,
        toc_enabled
    )
end

create_book(book::BonitoBook.Book; kw...) = RealBook(book; kw...)

"""
Custom jsrender for RealBook that adds academic book layout and features.
"""
function Bonito.jsrender(session::Session, real_book::RealBook)
    # Get the base book rendering
    book = real_book.book
    elements = BonitoBook.standard_setup!(session, book)

    # Create table of contents if enabled
    toc_sidebar = real_book.toc_enabled ? create_toc_sidebar_widget(session, real_book) : nothing

    # Wrap the book content with academic structure - optimized for embedding
    academic_book = DOM.div(
        elements,
        # Add custom CSS class for academic styling
        class = "real-book-container",

        # Left sidebar TOC (contained within parent container)
        toc_sidebar,

        # Main content area with proper centering
        DOM.div(
            # Main book content with academic wrapper
            DOM.div(
                book.cells,
                class = "book-main-content academic-content",
            ),
            # Footer with academic metadata
            create_footer(real_book),
            class = "book-main-area",
        )
    )
    return Bonito.jsrender(session, academic_book)
end


"""
    extract_headings_from_markdown(content::String)

Extract headings from markdown content for TOC generation.
Returns array of (level, text, id) tuples.
"""
function extract_headings_from_markdown(content::String)
    headings = []
    # Parse the markdown content properly
    parsed = Markdown.parse(content)
    # Walk through the markdown AST to find headings
    extract_headings_from_ast!(headings, parsed)
    return headings
end

get_level(::Markdown.Header{N}) where N = N

"""
    extract_headings_from_ast!(headings, ast)

Recursively extract headings from a Markdown AST.
"""
function extract_headings_from_ast!(headings, ast)
    if ast isa Markdown.Header
        level = get_level(ast)
        if length(ast.text) == 1 && first(ast.text) isa String
            text = only(ast.text)
            push!(headings, (level, text, text))
        end
    elseif hasproperty(ast, :content) && ast.content isa Vector
        # Recursively process nested content
        for item in ast.content
            extract_headings_from_ast!(headings, item)
        end
    end
end

"""
    extract_text_content(markdown_element)

Extract plain text content from markdown elements, handling inline formatting.
"""
function extract_text_content(element)
    if element isa String
        return element
    elseif element isa Vector
        return join([extract_text_content(item) for item in element], "")
    elseif hasfield(typeof(element), :content)
        return extract_text_content(element.content)
    elseif hasfield(typeof(element), :text)
        return element.text
    else
        return string(element)
    end
end

"""
Create table of contents sidebar widget.
"""
function create_toc_sidebar_widget(session::Session, real_book::RealBook)
    headings = [
        heading for cell in real_book.book.cells if cell.language == "markdown"
        for heading in extract_headings_from_markdown(cell.editor.source[])
    ]

    # Build TOC structure
    toc_items = []

    for (level, text, id) in headings
        # Skip the main title (level 1) if it matches the book title
        if level == 1 && text == real_book.title
            continue
        end
        # Create appropriate indentation based on heading level
        indent = min(level - 1, 3) * 12
        item = DOM.div(
            DOM.a(
                text,
                href = "#" * Bonito.URIs.escapeuri(id),
                class = "toc-link level-$(level)"
            ),
            class = "toc-item",
            style = "margin-left: $(indent)px;"
        )

        push!(toc_items, item)
    end

    # If no headings found, show a message
    if isempty(toc_items)
        toc_content = DOM.p(
            "No headings found in document.",
            class = "toc-no-headings"
        )
    else
        toc_content = DOM.div(toc_items...)
    end

    contents = DOM.details(
        DOM.summary("Contents"; class="toc-header"),
        toc_content;
        class="book-toc"
    )
    Bonito.onload(session, contents, js"""details => {
        const narrow = matchMedia("(max-width: 840px)");
        if (!narrow.matches) details.open = true;
        details.addEventListener("click", event => {
            if (narrow.matches && event.target.closest(".toc-link")) details.open = false;
        });
    }""")
    return DOM.nav(contents; class="book-toc-sidebar", ariaLabel="Table of contents")
end

"""
Render an author credit when the example provides one.
"""
function create_footer(real_book::RealBook)
    isempty(real_book.author) && return nothing
    return DOM.p(real_book.author; class = "book-footer")
end

end
