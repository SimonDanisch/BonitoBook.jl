module SlideshowBooks

using Bonito
using BonitoBook

"""
    SlideshowBook(book; branding_text="", branding_logo=nothing, footer_text="")

Show a notebook as slides. A horizontal rule (`---`) in a Markdown cell starts
a new slide. `branding_text` and the image file `branding_logo` appear in a
corner of every slide, `footer_text` at the bottom.

    BonitoBook.book("talk.md"; plugin = SlideshowBook)
"""
struct SlideshowBook <: BonitoBook.AbstractBook
    book::BonitoBook.Book
    branding_text::String
    branding_logo::Union{String, Nothing}
    footer_text::String

    function SlideshowBook(book::BonitoBook.Book; branding_text="", branding_logo=nothing, footer_text="")
        isnothing(branding_logo) || isfile(branding_logo) || error(
            "SlideshowBook: there is no file $(repr(branding_logo)) for `branding_logo`. " *
            "In `book.jl`, name it relative to that file: `joinpath(@__DIR__, \"logo.svg\")`."
        )
        # A click on a slide should not open its Markdown source
        for cell in book.cells
            if cell.language == "markdown"
                cell.editor.markdown_focus_edit[] = false
            end
        end
        return new(book, branding_text, branding_logo, footer_text)
    end
end

include("styles.jl")

function Bonito.jsrender(session::Session, slideshow::SlideshowBook)
    book = slideshow.book

    progress_container = DOM.div(
        DOM.div(class="progress-bar"),
        class="progress-container"
    )
    tooltip_content = "Slide navigation:\n• Arrow keys to navigate\n• Click progress bar to jump to position"
    progress_tooltip = BonitoBook.Tooltip(progress_container, tooltip_content)

    branding_elements = []
    if !isnothing(slideshow.branding_logo)
        push!(branding_elements, DOM.img(src=Asset(slideshow.branding_logo), alt=""))
    end
    if !isempty(slideshow.branding_text)
        push!(branding_elements, slideshow.branding_text)
    end
    branding = isempty(branding_elements) ? nothing : DOM.div(branding_elements..., class="slideshow-branding")
    footer = isempty(slideshow.footer_text) ? nothing : DOM.div(slideshow.footer_text, class="slideshow-footer")

    # Branding, footer and progress bar hang on rails without height that stick
    # to the upper and the lower edge of the window, within the slides.
    slideshow_container = DOM.div(
        DOM.div(branding, class="slideshow-rail slideshow-top"),
        DOM.div(book.cells..., class="slideshow-content"),
        DOM.div(footer, class="slideshow-rail slideshow-bottom"),
        DOM.div(progress_tooltip, class="slideshow-rail slideshow-progress"),
        class="slideshow-container"
    )

    navigation_js = js"""
        (function() {
            const slideshow_container = $(slideshow_container);
            const progress_container = slideshow_container.querySelector('.progress-container');
            const progress_bar = slideshow_container.querySelector('.progress-bar');
            const content_container = slideshow_container.querySelector('.slideshow-content');

            // Every slide: the element it starts with and the rule that ends it (none ends the last slide)
            let slides = [];
            let current_slide = 1;

            // The element after `el`. A rule that ends its cell starts the slide at the next cell.
            function following(el) {
                if (el.nextElementSibling) {
                    return el.nextElementSibling;
                }
                let cell = el;
                while (cell.parentElement && cell.parentElement !== content_container) {
                    cell = cell.parentElement;
                }
                return cell.nextElementSibling;
            }

            // Whether a slide can start with `el`
            function shows_content(el) {
                return el.offsetHeight > 0 && el.tagName !== 'SCRIPT' && el.tagName !== 'STYLE' &&
                    el.textContent.trim() !== '';
            }

            function find_slides() {
                slides.forEach((slide) => slide.start.classList.remove('slide-start'));
                const first_element = content_container.firstElementChild;
                slides = first_element ? [{start: first_element, rule: null}] : [];
                content_container.querySelectorAll('hr').forEach((rule) => {
                    let next_element = following(rule);
                    while (next_element && !shows_content(next_element)) {
                        next_element = following(next_element);
                    }
                    if (next_element && slides.length > 0) {
                        slides[slides.length - 1].rule = rule;
                        slides.push({start: next_element, rule: null});
                    }
                });
                slides.forEach((slide) => slide.start.classList.add('slide-start'));
                current_slide = Math.min(current_slide, Math.max(slides.length, 1));
            }

            // The height of a slide, which the stylesheet sets as the least height of the slideshow
            function slide_height() {
                return parseFloat(getComputedStyle(slideshow_container).minHeight) || 0;
            }

            // Every slide fills the window, so the next slide starts one window further down:
            // the rule that ends a slide gets the height that its slide leaves free.
            function layout_slides() {
                const height = slide_height();
                const top = (el) => el.getBoundingClientRect().top;
                const free = slides.map((slide, i) => {
                    if (slide.rule) {
                        const rule = slide.rule.getBoundingClientRect();
                        return height - (rule.top - top(slide.start)) - (top(slides[i + 1].start) - rule.bottom);
                    }
                    // The last slide ends with the content, below the space it has got so far
                    const style = getComputedStyle(content_container);
                    const space = parseFloat(style.getPropertyValue('--last-slide-space')) || 0;
                    const slide_top = top(slide.start) - parseFloat(style.paddingTop);
                    return height - (content_container.getBoundingClientRect().bottom - space - slide_top);
                });
                slides.forEach((slide, i) => {
                    const space = Math.max(0, free[i]) + 'px';
                    if (slide.rule) {
                        slide.rule.style.setProperty('--slide-space', space);
                    } else {
                        // set on the slideshow, so the stylesheet of a hosting page can overrule it for the content
                        slideshow_container.style.setProperty('--last-slide-space', space);
                    }
                });
            }

            function show_progress() {
                progress_bar.style.width = (slides.length === 0 ? 0 : current_slide / slides.length * 100) + '%';
            }

            // The slide that fills most of the window. At the end of the page that is the
            // last slide, however little of the window a hosting page lets it fill.
            function slide_at_scroll() {
                const page = document.documentElement;
                if (window.innerHeight + window.scrollY >= page.scrollHeight - 1) {
                    return Math.max(slides.length, 1);
                }
                const middle = window.innerHeight - slide_height() / 2;
                let found = 1;
                slides.forEach((slide, i) => {
                    if (slide.start.getBoundingClientRect().top <= middle) {
                        found = i + 1;
                    }
                });
                return found;
            }

            function go_to_slide(slide_number) {
                if (slide_number < 1 || slide_number > slides.length) return;
                current_slide = slide_number;
                slides[current_slide - 1].start.scrollIntoView({behavior: 'smooth', block: 'start'});
                show_progress();
            }

            // Lay the slides out again in the next frame; `changed` says that cells or rules came or went
            let scheduled = false;
            let slides_changed = false;
            function schedule_layout(changed) {
                slides_changed = slides_changed || changed;
                if (scheduled) return;
                scheduled = true;
                requestAnimationFrame(() => {
                    scheduled = false;
                    if (slides_changed) {
                        slides_changed = false;
                        find_slides();
                    }
                    layout_slides();
                    show_progress();
                });
            }

            progress_container.addEventListener('click', function(e) {
                const rect = progress_container.getBoundingClientRect();
                const click_position = (e.clientX - rect.left) / rect.width;
                go_to_slide(Math.max(1, Math.ceil(click_position * slides.length)));
            });

            let scroll_timeout;
            document.addEventListener('scroll', function() {
                clearTimeout(scroll_timeout);
                scroll_timeout = setTimeout(() => {
                    current_slide = slide_at_scroll();
                    show_progress();
                }, 150);
            });

            document.addEventListener('keydown', function(e) {
                const active_element = document.activeElement;
                const is_editing = active_element && (
                    active_element.tagName === 'INPUT' ||
                    active_element.tagName === 'TEXTAREA' ||
                    active_element.contentEditable === 'true' ||
                    active_element.closest('.monaco-editor') !== null ||
                    active_element.closest('.cell-editor') !== null
                );
                if (is_editing) return;
                if (e.key === 'ArrowRight') {
                    e.preventDefault();
                    go_to_slide(current_slide + 1);
                } else if (e.key === 'ArrowLeft') {
                    e.preventDefault();
                    go_to_slide(current_slide - 1);
                }
            });

            // Plots that load, text that wraps and edited cells change how much of the window a slide fills
            new ResizeObserver(() => schedule_layout(false)).observe(content_container);
            new MutationObserver(() => schedule_layout(true)).observe(content_container, {childList: true, subtree: true});
            window.addEventListener('resize', () => schedule_layout(false));

            find_slides();
            layout_slides();
            show_progress();
        })();
    """

    elements = BonitoBook.standard_setup!(session, book)
    presentation_wrapper = DOM.div(
        elements, slideshow_container, navigation_js,
        class="presentation-themed-slideshow"
    )
    return Bonito.jsrender(session, presentation_wrapper)
end

export SlideshowBook

end
