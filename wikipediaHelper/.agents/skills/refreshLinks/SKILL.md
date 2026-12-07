---
name: refreshLinks
description: Downloads source (wikicode) from given article of Polish Wikipedia, and try to find external links, then print them in an STD output
argument-hint: <article-name>
---

# refreshLinks

## Step 1: Download source of an article

Fetch this website to get the source of Wikipedia Article. It should be in HTML element called 'textarea'.

`https://pl.wikipedia.org/w/index.php?title=<article-name>&action=edit`

## Step 2: Extract all links.

External links are stored in wikicode template starting with:
'{{cytuj stronę' or 'Cytuj stronę'. Parameter called: 'url' is an external link, that we are looking for. It should look like a web URL link.

## Step 3: Print all links.

Print all links found in the source. Every one starting with a new line.