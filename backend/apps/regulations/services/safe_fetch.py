import ipaddress
import socket
from urllib.error import HTTPError, URLError
from urllib.parse import urlparse
from urllib.request import HTTPRedirectHandler, Request, build_opener


USER_AGENT = "RAQTIVA-RegulationMonitor/1.0"


def validate_public_https_url(url, expected_host=None):
    parsed = urlparse(url)
    if parsed.scheme != "https" or not parsed.hostname or parsed.username or parsed.password:
        raise ValueError("منبع مقررات باید نشانی HTTPS معتبر و بدون اطلاعات ورود داشته باشد.")
    host = parsed.hostname.lower()
    if expected_host and host != expected_host.lower():
        raise ValueError("تغییر میزبان در مسیر انتقال مجاز نیست.")
    try:
        addresses = {item[4][0] for item in socket.getaddrinfo(host, parsed.port or 443, type=socket.SOCK_STREAM)}
    except OSError as exc:
        raise ValueError("نام میزبان منبع قابل resolve نیست.") from exc
    if not addresses:
        raise ValueError("نشانی منبع به IP عمومی resolve نشد.")
    for address in addresses:
        ip = ipaddress.ip_address(address)
        if (
            ip.is_private or ip.is_loopback or ip.is_link_local
            or ip.is_reserved or ip.is_multicast or ip.is_unspecified
        ):
            raise ValueError("دسترسی به نشانی‌های شبکه داخلی یا رزروشده مجاز نیست.")
    return host


class _SameHostRedirect(HTTPRedirectHandler):
    def __init__(self, host):
        self.host = host

    def redirect_request(self, req, fp, code, msg, headers, newurl):
        validate_public_https_url(newurl, expected_host=self.host)
        return super().redirect_request(req, fp, code, msg, headers, newurl)


def fetch_url(url, max_bytes=2 * 1024 * 1024, timeout=20):
    host = validate_public_https_url(url)
    request = Request(url, headers={"User-Agent": USER_AGENT, "Accept": "text/html,application/pdf,*/*"})
    opener = build_opener(_SameHostRedirect(host))
    try:
        with opener.open(request, timeout=timeout) as response:
            content = response.read(max_bytes + 1)
            if len(content) > max_bytes:
                raise ValueError("حجم پاسخ منبع از حد مجاز بیشتر است.")
            return content, response.headers.get("Content-Type", "").lower()
    except (HTTPError, URLError, TimeoutError) as exc:
        raise ValueError(f"دریافت منبع مقررات ناموفق بود: {exc}") from exc
