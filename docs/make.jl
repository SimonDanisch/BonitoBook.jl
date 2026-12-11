title = "BonitoBook Documentation"
link = "https://bonitobook.org/website/"
description = "Interactive notebooks powered by Julia and Bonito"

# Load packages
using CondaPkg
using PythonCall # Enable Python integration

using BonitoBook
using BonitoBook.Bonito
using Markdown

# Include our website module
include("src/Website.jl")

# Build static site
dir = Website.export_site(joinpath(@__DIR__, "build"))

using BonitoSites

# Generate RSS feed
rss_path = joinpath(dir, "rss.xml")
entries = map(Website.all_posts()) do (_, entry)
    url = replace(entry.link, "./" => link; count=1) * "/"
    BonitoSites.SiteEntry(entry.title, url, entry.description, entry.date, "", entry.bsky_link)
end
BonitoSites.generate_rss_feed(entries, rss_path; title, link, description)

# Deploy to GitHub Pages
BonitoSites.deploy(
    "github.com/SimonDanisch/BonitoBook.jl.git";
    target=dir,
    push_preview=true,
    devbranch="main",
    devurl="website"
)
