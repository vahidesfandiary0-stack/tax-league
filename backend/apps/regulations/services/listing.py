from html.parser import HTMLParser
from urllib.parse import urljoin, urlparse


class _PdfLinkParser(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.links = []
        self._href = None
        self._text = []

    def handle_starttag(self, tag, attrs):
        if tag.lower() == "a":
            attrs = dict(attrs)
            self._href = attrs.get("href")
            self._text = []

    def handle_data(self, data):
        if self._href is not None:
            self._text.append(data)

    def handle_endtag(self, tag):
        if tag.lower() == "a" and self._href is not None:
            self.links.append((self._href, " ".join(" ".join(self._text).split())))
            self._href = None
            self._text = []


def extract_pdf_links(html, base_url, max_links=100):
    parser = _PdfLinkParser()
    parser.feed(html.decode("utf-8", errors="replace") if isinstance(html, bytes) else html)
    base = urlparse(base_url)
    found = []
    seen = set()
    for href, title in parser.links:
        url = urljoin(base_url, href)
        parsed = urlparse(url)
        if parsed.scheme != "https" or parsed.hostname != base.hostname:
            continue
        if not parsed.path.lower().endswith(".pdf") or url in seen:
            continue
        seen.add(url)
        found.append({"url": url, "title": title[:1000]})
        if len(found) >= max_links:
            break
    return found
