"""Set the game title and description in a Flutter Web entry page."""

from html import escape
from html.parser import HTMLParser
import re


class WebHead(HTMLParser):
    def __init__(self, html):
        super().__init__()
        self.html = html
        self.line_starts = [0, *(match.end() for match in re.finditer('\n', html))]
        self.in_head = False
        self.head_end = None
        self.title_start = None
        self.replaced_spans = []

    def source_offset(self):
        line, column = self.getpos()
        return self.line_starts[line - 1] + column

    def handle_starttag(self, tag, attrs):
        if tag == 'head' and self.head_end is None:
            self.in_head = True
        if not self.in_head or self.title_start is not None:
            return
        if tag == 'title':
            self.title_start = self.source_offset()
        elif tag == 'meta' and (dict(attrs).get('name') or '').lower() == 'description':
            start = self.source_offset()
            self.replaced_spans.append((start, start + len(self.get_starttag_text()), 'description'))

    def handle_endtag(self, tag):
        if not self.in_head:
            return
        if tag == 'title' and self.title_start is not None:
            end = self.html.index('>', self.source_offset()) + 1
            self.replaced_spans.append((self.title_start, end, 'title'))
            self.title_start = None
        elif tag == 'head':
            self.in_head = False
            self.head_end = self.source_offset()


def set_web_metadata(html, name, description):
    head = WebHead(html)
    head.feed(html)
    head.close()
    if head.head_end is None or head.title_start is not None:
        raise ValueError('Web 入口缺少完整的 <head> 或 <title> 标签。')

    metadata = {
        'title': f'<title>{escape(name)}</title>',
        'description': f'<meta name="description" content="{escape(description)}">',
    }
    end = 0
    updated = []
    for start, stop, key in head.replaced_spans:
        updated.extend((html[end:start], metadata.pop(key, '')))
        end = stop
    updated.append(html[end:head.head_end])
    updated.extend(f'  {tag}\n' for tag in metadata.values())
    updated.append(html[head.head_end:])
    return ''.join(updated)
