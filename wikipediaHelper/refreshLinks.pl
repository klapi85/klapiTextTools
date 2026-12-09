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
## Implements steps 1 and 2 of the refreshLinks skill
## (.agents/skills/refreshLinks/SKILL.md):
##   1. download the wikicode of a Polish Wikipedia article,
##   2. extract all {{Cytuj stronę ...}} templates that have a 'url' parameter
##      (together with the optional 'data' parameter).
## Results are printed to STDOUT as tab-separated lines: url<TAB>data

## Usage:
##   perl refreshLinks.pl <article-name>            download and print links
##   perl refreshLinks.pl -s source.txt <article>   also save downloaded wikicode
##   perl refreshLinks.pl -f source.txt             parse a local wikicode file

use strict;
use warnings;
use utf8;
use open qw(:std :encoding(UTF-8));
use Encode qw(decode encode);
use Getopt::Long;
use HTTP::Tiny;
use URI::Escape qw(uri_escape_utf8);

my ($saveFile, $inputFile);
GetOptions(
    's|save=s' => \$saveFile,
    'f|file=s' => \$inputFile,
) or usage();

my $wikicode;
if (defined $inputFile)
{
    $wikicode = readFile($inputFile);
}
else
{
    my $article = shift @ARGV // usage();
    $article = decode('UTF-8', $article) unless utf8::is_utf8($article);
    $wikicode = downloadSource($article);
    writeFile($saveFile, $wikicode) if defined $saveFile;
}

my @links = extractLinks($wikicode);

if (!@links)
{
    print "No links found in the source.\n";
    exit 0;
}

for my $link (@links)
{
    print join("\t", $link->{url}, $link->{data} // ''), "\n";
}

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

## Returns a list of { url => ..., data => ... } hashes, in source order.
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

        my %param;
        for my $p (@parts)
        {
            next unless $p =~ /^\s*([^=]+?)\s*=\s*(.*?)\s*$/s;
            $param{lc $1} = $2;
        }

        my $url = $param{url};
        next unless defined $url && $url =~ m{^(?:https?:)?//\S+$}i;

        my $date = $param{data};
        $date = undef if defined $date && $date eq '';

        push @result, { url => $url, data => $date };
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
## Helpers
## ---------------------------------------------------------------------------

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
  $0 <article-name>               download article and print its links
  $0 -s <out.txt> <article-name>  same, and save the wikicode to a file
  $0 -f <source.txt>              extract links from a local wikicode file
Output: one link per line, "url<TAB>data" (data may be empty).
EOF
}
