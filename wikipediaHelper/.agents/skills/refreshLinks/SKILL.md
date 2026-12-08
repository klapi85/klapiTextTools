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
'{{cytuj stronę' or 'Cytuj stronę'. Parameter called: 'url' is an external link, that we are looking for. It should look like a web URL link. There are also other parameters like 'data' which means date and looks like YYYY-MM-DD (eg. 2023-10-30). Those parameters are optional, but if they exist, we should extract them too. If there is no 'url' parameter, then we should ignore this template.

## Step 3: Print all links.

Prepare a html page with all links found in the source. Results should be presented in a table with two columns. Link which is clickable. Please add alonther colums with the date if it exists. If there is no date, then leave it empty. If there are no links found, then print a message: "No links found in the source."
