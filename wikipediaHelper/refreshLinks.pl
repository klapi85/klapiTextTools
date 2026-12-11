#!/usr/bin/perl
##  Author  : Wojciech Kuchta
##  Created : 2026-12-09
##
##  This program is free software; you can redistribute it and/or modify
##  it under the terms of the GNU General Public License as published by
##  the Free Software Foundation; either version 2 of the License, or
##  (at your option) any later version.
##
##  This program is distributed in the hope that it will be useful,
##  but WITHOUT ANY WARRANTY; without even the implied warranty of
##  MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
##  GNU General Public License for more details.

## Info:
## Implements the refreshLinks skill (.agents/skills/refreshLinks/SKILL.md):
##   1. download the wikicode of a Polish Wikipedia article,
##   2. extract all {{Cytuj stronę ...}} templates that have a 'url' parameter,
##      keeping every parameter of the template,
##   3. write an HTML page (links.html) with a table of the links and print
##      its path to STDOUT.
## Table columns: url, data dostępu, data, opublikowany (always present), then
## every other parameter found in any template, in order of first appearance.
## A missing or empty parameter is shown as "-"; URL values are clickable.

## Usage:
##   perl refreshLinks.pl <article-name>            download and write links.html
##   perl refreshLinks.pl -o out.html <article>     write to another file
##   perl refreshLinks.pl -s source.txt <article>   also save downloaded wikicode
##   perl refreshLinks.pl -f source.txt             parse a local wikicode file

use strict;
use warnings;
use utf8;
use open qw(:std :encoding(UTF-8));
use Encode qw(decode encode);
use File::Spec;
use Getopt::Long;
use HTTP::Tiny;
use URI::Escape qw(uri_escape_utf8);

## Columns that are always shown, in this order (see SKILL.md, step 3).
my @FIXED_COLUMNS = ('url', 'data dostępu', 'data', 'opublikowany');

my ($saveFile, $inputFile);
my $outFile = 'links.html';
GetOptions(
    's|save=s'   => \$saveFile,
    'f|file=s'   => \$inputFile,
    'o|output=s' => \$outFile,
) or usage();

my ($wikicode, $article);
if (defined $inputFile)
{
    $wikicode = readFile($inputFile);
}
else
{
    $article = shift @ARGV // usage();
    $article = decode('UTF-8', $article) unless utf8::is_utf8($article);
    $article =~ s/_/ /g;
    $wikicode = downloadSource($article);
    writeFile($saveFile, $wikicode) if defined $saveFile;
}

my @links = extractLinks($wikicode);
writeFile($outFile, buildHtml($article, \@links));

print "No links found in the source.\n" unless @links;
print File::Spec->rel2abs($outFile), "\n";

exit 0;

## ---------------------------------------------------------------------------
## Step 1: download
## ---------------------------------------------------------------------------

## Downloads the raw wikicode. action=raw returns exactly what is inside the
## edit page's <textarea>, without HTML escaping, so no HTML parsing is needed.
sub downloadSource
{
    my ($article) = @_;
    (my $title = $article) =~ s/ /_/g;
    my $url = 'https://pl.wikipedia.org/w/index.php?title='
            . uri_escape_utf8($title) . '&action=raw';

    my $http = HTTP::Tiny->new(
        agent   => 'klapiTextTools-wikipediaHelper/0.1 (refreshLinks.pl)',
        timeout => 30,
    );
    my $res = $http->get($url);

    if ($res->{status} == 404)
    {
        die "Article '$article' not found on pl.wikipedia.org\n";
    }
    if (!$res->{success})
    {
        die "Download failed: $res->{status} $res->{reason}\n";
    }
    return decode('UTF-8', $res->{content});
}

## ---------------------------------------------------------------------------
## Step 2: extract links
## ---------------------------------------------------------------------------

## Returns a list of hashes, one per template in source order. Each hash maps
## parameter name (lower-cased, whitespace normalised) to its value, plus
## '_order' => [names in the order they appear in the template].
sub extractLinks
{
    my ($text) = @_;
    my @result;

    for my $tpl (findTemplates($text))
    {
        my @parts = splitTopLevel($tpl, '|');
        my $name  = shift @parts;
        $name =~ s/^\s+|\s+$//g;
        $name =~ s/_/ /g;
        $name =~ s/\s+/ /g;
        next unless $name =~ /^cytuj stronę$/i;

        my (%param, @order);
        for my $p (@parts)
        {
            next unless $p =~ /^\s*([^=]+?)\s*=\s*(.*?)\s*$/s;
            my ($key, $value) = (lc $1, $2);
            $key =~ s/\s+/ /g;
            push @order, $key unless exists $param{$key};
            $param{$key} = $value;
        }

        next unless defined $param{url} && isUrl($param{url});

        $param{_order} = \@order;
        push @result, \%param;
    }
    return @result;
}

## Finds every {{...}} template (including nested ones) and returns its inner
## content (without the outer braces). Handles nesting by tracking depth.
sub findTemplates
{
    my ($text) = @_;
    my (@stack, @found);
    my $len = length $text;

    for (my $i = 0; $i < $len - 1; $i++)
    {
        my $two = substr($text, $i, 2);
        if ($two eq '{{')
        {
            push @stack, $i + 2;
            $i++;
        }
        elsif ($two eq '}}' && @stack)
        {
            my $start = pop @stack;
            push @found, [$start, substr($text, $start, $i - $start)];
            $i++;
        }
    }
    return map { $_->[1] } sort { $a->[0] <=> $b->[0] } @found;
}

## Splits on a separator only at the top level, i.e. not inside nested
## {{templates}} or [[wikilinks]] (which may contain '|' themselves).
sub splitTopLevel
{
    my ($text, $sep) = @_;
    my @parts;
    my $depth = 0;
    my $cur   = '';
    my $len   = length $text;

    for (my $i = 0; $i < $len; $i++)
    {
        my $two = substr($text, $i, 2);
        if ($two eq '{{' || $two eq '[[')
        {
            $depth++;
            $cur .= $two;
            $i++;
        }
        elsif (($two eq '}}' || $two eq ']]') && $depth > 0)
        {
            $depth--;
            $cur .= $two;
            $i++;
        }
        elsif ($depth == 0 && substr($text, $i, 1) eq $sep)
        {
            push @parts, $cur;
            $cur = '';
        }
        else
        {
            $cur .= substr($text, $i, 1);
        }
    }
    push @parts, $cur;
    return @parts;
}

## ---------------------------------------------------------------------------
## Step 3: HTML page
## ---------------------------------------------------------------------------

## Builds the links.html page: a table with the fixed columns followed by every
## other parameter found in any template (in order of first appearance).
sub buildHtml
{
    my ($article, $links) = @_;

    my @columns = @FIXED_COLUMNS;
    my %seen    = map { $_ => 1 } @columns;
    for my $link (@$links)
    {
        for my $key (@{ $link->{_order} })
        {
            push @columns, $key unless $seen{$key}++;
        }
    }

    my $heading = 'Links';
    my $title   = 'Links';
    if (defined $article)
    {
        (my $path = $article) =~ s/ /_/g;
        my $wikiUrl = 'https://pl.wikipedia.org/wiki/'
                    . uri_escape_utf8($path, '^A-Za-z0-9\-._~()');
        $heading .= ': <a href="' . htmlEscape($wikiUrl) . '">'
                  . htmlEscape($article) . '</a>';
        $title   .= ' – ' . htmlEscape($article);
    }

    my $content;
    if (@$links)
    {
        $content = "<table>\n<tr>"
                 . join('', map { '<th>' . htmlEscape($_) . '</th>' } @columns)
                 . "</tr>\n";
        for my $link (@$links)
        {
            $content .= '<tr>'
                      . join('', map { '<td>' . htmlCell($link->{$_}) . '</td>' } @columns)
                      . "</tr>\n";
        }
        $content .= "</table>\n";
    }
    else
    {
        $content = "<p>No links found in the source.</p>\n";
    }

    return <<"HTML";
<!DOCTYPE html>
<html lang="pl">
<head>
<meta charset="UTF-8">
<title>$title</title>
<style>
body { font-family: sans-serif; margin: 2em; }
table { border-collapse: collapse; }
th, td { border: 1px solid #aaa; padding: 6px 10px; text-align: left; vertical-align: top; }
th { background: #eee; }
</style>
</head>
<body>
<h1>$heading</h1>
$content</body>
</html>
HTML
}

## One table cell: "-" when missing or empty, a link when the value is a URL,
## otherwise the escaped value.
sub htmlCell
{
    my ($value) = @_;
    return '-' if !defined $value || $value eq '';
    my $text = htmlEscape($value);
    return isUrl($value) ? qq{<a href="$text">$text</a>} : $text;
}

## ---------------------------------------------------------------------------
## Helpers
## ---------------------------------------------------------------------------

sub isUrl
{
    my ($value) = @_;
    return $value =~ m{^(?:https?:)?//\S+$}i;
}

sub htmlEscape
{
    my ($text) = @_;
    $text =~ s/&/&amp;/g;
    $text =~ s/</&lt;/g;
    $text =~ s/>/&gt;/g;
    $text =~ s/"/&quot;/g;
    return $text;
}

sub readFile
{
    my ($file) = @_;
    open(my $fh, '<:encoding(UTF-8)', $file) or die "Cannot read '$file': $!\n";
    local $/;
    my $content = <$fh>;
    close $fh;
    return $content;
}

sub writeFile
{
    my ($file, $content) = @_;
    open(my $fh, '>:encoding(UTF-8)', $file) or die "Cannot write '$file': $!\n";
    print $fh $content;
    close $fh;
}

sub usage
{
    die <<"EOF";
Usage:
  $0 <article-name>                download article, write links.html
  $0 -o <out.html> <article-name>  write the page to another file
  $0 -s <out.txt> <article-name>   also save the wikicode to a file
  $0 -f <source.txt>               extract links from a local wikicode file
Output: HTML page with a table of links; its path is printed to STDOUT.
EOF
}
