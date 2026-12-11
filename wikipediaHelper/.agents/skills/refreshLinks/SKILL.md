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
'{{cytuj stronę' or '{{Cytuj stronę'. Parameter called: 'url' is an external link, that we are looking for. It should look like a web URL link. There are also other parameters like 'data dostępu' which means date and looks like YYYY-MM-DD (eg. 2023-10-30). Those parameters are optional, but if they exist, we should extract them too. If there is no 'url' parameter, then we should ignore this template.

## Step 3: Print all links.

Prepare a html page with all links found in the source. Results should be presented in a table with columns:
 * url - clickable link to the external page.
 * data dostępu - a date in format YYYY-MM-DD.
 * data - a date in format YYYY-MM-DD.
 * opublikowany - if it's an URL then create clickable link to the external page.

If any of those parameters does not exist, then leave the cell with "-".

Below the table, add an editable 'textarea' with the full source (wikicode) of the article downloaded in Step 1, so links can be changed there. The source has to be passed to this step together with the extracted parameters. Escape it as HTML (at least '&', '<' and '>') so it shows exactly as on Wikipedia.

Next to the textarea's heading add a "Copy" button that copies the (possibly edited) textarea content to the clipboard. Interactive features of the page live in a separate file, 'links.js' (next to refreshLinks.pl), which the page loads with a 'script' tag.

In every row, the "data dostępu" cell has a small button next to the value. When it is pressed, it finds the related '{{cytuj stronę' template in the textarea and sets its 'data dostępu' parameter to the current date in format YYYY-MM-DD, replacing the old value (or adding the parameter if the template does not have it). The table cell shows the new date too. The template is found in the textarea's current text, so it still works after the textarea was edited (e.g. the link was changed).

Save the html page to a file called 'links.html' and print the path to this file in an STD output.