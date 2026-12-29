# Blog page showing all BonitoBook blog posts

using BonitoSites
using BonitoSites.Dates

blogposts(files...) = normpath(joinpath(@__DIR__, "blogposts", files...))

function all_posts()
    folders = filter(isdir, readdir(blogposts(); join=true))
    entries = map(folders) do dir
        dir = normpath(dir)
        path = joinpath(dir, "post.xml")
        return dir => BonitoSites.from_xml(path)
    end
    return sort!(entries; by=x -> x[2].date, rev=true)
end

# The date of a post as the site shows it, such as "10 Oct 2025"
post_date(entry) = DOM.time(Dates.format(entry.date, "d u Y");
    datetime=Dates.format(entry.date, "yyyy-mm-dd"), class="post-date")

# The picture or video of a post
function post_media(entry)
    isempty(entry.image) && return nothing
    if endswith(entry.image, ".mp4")
        return DOM.video(src=Asset(entry.image), autoplay=true, loop=true, muted=true, playsinline=true)
    end
    return DOM.img(src=Asset(entry.image), alt="")
end

# The card of a post on the blog page
function BlogCard(entry)
    link = Bonito.Link(replace(entry.link, "./" => "/"))
    media = post_media(entry)
    return DOM.article(
        DOM.h2(DOM.a(entry.title; href=link), class="blog-title"),
        DOM.p(entry.description, class="blog-description"),
        # a click on the picture opens the post too; the keyboard has the title for that
        isnothing(media) ? nothing : DOM.a(media; href=link, tabindex="-1", ariaHidden="true"),
        post_date(entry);
        class="blog-card"
    )
end

function add_blogposts!(routes)
    entries = all_posts()
    for (dir, entry) in entries
        route = replace(entry.link, "./" => "/")
        routes[route] = App(title=entry.title) do
            # Use BonitoBook's InlineBook to render the markdown file
            post_file = joinpath(dir, "post.md")
            book = notebook(post_file)

            # Bluesky comments if available
            bsky = isempty(entry.bsky_link) ? nothing : BonitoSites.BlueSkyComment(entry.bsky_link)

            content = DOM.div(
                post_date(entry),
                book,
                bsky,
                class="blog-post-content example-notebook"
            )

            return Page(content, "/blog")
        end
    end
    return routes
end

function blog()
    intro = DOM.section(
        DOM.h1("Blog", class="section-title"),
        DOM.p(
            "Stay updated with the latest BonitoBook news, features, and tutorials.",
            class="section-content"
        )
    )

    # RSS feed link
    rss_link = DOM.link(
        rel="alternate",
        type="application/rss+xml",
        title="BonitoBook Blog RSS feed",
        href="../rss.xml"
    )

    blog_list = DOM.div(
        [BlogCard(entry) for (_, entry) in all_posts()];
        class="blog-list"
    )

    content = DOM.div(
        rss_link,
        intro,
        blog_list;
        class="blog-content"
    )

    return Page(content, "/blog")
end

export blog, add_blogposts!, all_posts
