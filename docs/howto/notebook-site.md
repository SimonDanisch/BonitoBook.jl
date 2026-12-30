# Build a site from several notebooks

`BonitoBook.notebook_site` turns a list of notebooks into the pages of one site. Each page shows a notebook with its results, a list of all pages, and links to the previous and next page.

## Make the pages

```julia
using BonitoBook, BonitoBook.Bonito

routes = BonitoBook.notebook_site(["intro.md", "methods.md", "results.md"]; title = "My book")
```

The notebooks are the pages, in this order. The first one is the page at `/`, the others are at `/methods` and `/results`, after their file names. To take all Markdown notebooks of a folder, sorted by name, pass the folder:

```julia
routes = BonitoBook.notebook_site("chapters"; title = "My book")
```

A link to a page shows the first heading of its notebook. To set the text yourself, pass a pair:

```julia
routes = BonitoBook.notebook_site(["Start here" => "intro.md", "methods.md"])
```

## Look at the site

`routes` are Bonito `Routes`, so a Bonito server shows them:

```julia
server = Bonito.Server("127.0.0.1", 8080)
route!(server, routes)
```

Open `http://127.0.0.1:8080/`. A page opens its notebook and runs all cells when you request it, so a reload shows what you changed in the file. Load the packages that the notebooks use, for example `using WGLMakie`, before you start the server.

## Write static files

```julia
BonitoBook.export_site("build", routes)
```

This writes `build/index.html` and one folder per page, with links that work under any address, for example on GitHub Pages. `export_site` fails if a page could not be rendered or a cell threw, and names the page, the notebook and the cell. A broken notebook does not end up on the site unnoticed.

A static page shows the results of the cells. Figures of WGLMakie stay interactive. Code that needs Julia, such as the callback of a slider, does not run without a server.

## Plugins and styles

Every page opens its notebook the way `BonitoBook.book` does: with the plugin of the `book.jl` in its folder and with its `style.jl`. To show all pages with one plugin, pass it:

```julia
routes = BonitoBook.notebook_site("chapters"; plugin = SlideshowBook)
```

Notebooks in one folder can share a `.bbook/` folder with a `style.jl`, see the [styling guide](https://bonitobook.org/website/howto/customize-styling/). The bar and the links of the site use the colors of the notebook's theme.

## Use your own layout

`layout` is a function of the site, the index of the page and the notebook, and returns what the page shows. `site.pages` are the pages with their `title` and `route`:

```julia
function my_page(site, index, notebook)
    links = [DOM.a(page.title; href = Bonito.Link(page.route)) for page in site.pages]
    return DOM.div(DOM.nav(links...), DOM.h1(site.title), notebook)
end

routes = BonitoBook.notebook_site("chapters"; title = "My book", layout = my_page)
```

Use `Bonito.Link` for links between pages. It makes addresses that work on a server and in static files.

`export_site` takes any Bonito `Routes`. Pages you write yourself can sit next to the notebooks:

```julia
routes["/about"] = App(() -> DOM.div(DOM.h1("About"), BonitoBook.InlineBook("about.md")))
```
