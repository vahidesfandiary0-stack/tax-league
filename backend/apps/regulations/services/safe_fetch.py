import http.client
import ipaddress
import socket
import ssl
from urllib.parse import urljoin, urlsplit


USER_AGENT = "RAQTIVA-RegulationMonitor/1.0"
_REDIRECT_CODES = {301, 302, 303, 307, 308}
_MAX_REDIRECTS = 5


def _resolve_public_addresses(host, port):
    try:
        records = socket.getaddrinfo(host, port, type=socket.SOCK_STREAM)
    except OSError as exc:
        raise ValueError("نام میزبان منبع قابل resolve نیست.") from exc

    addresses = {record[4][0] for record in records}
    if not addresses:
        raise ValueError("نشانی منبع به IP عمومی resolve نشد.")

    for address in addresses:
        ip = ipaddress.ip_address(address)
        if not ip.is_global:
            raise ValueError("دسترسی به نشانی‌های شبکه داخلی یا رزروشده مجاز نیست.")
    return sorted(addresses)


def validate_public_https_url(url, expected_host=None):
    parsed = urlsplit(url)
    if (
        parsed.scheme.lower() != "https"
        or not parsed.hostname
        or parsed.username is not None
        or parsed.password is not None
        or parsed.fragment
    ):
        raise ValueError("منبع مقررات باید نشانی HTTPS معتبر و بدون اطلاعات ورود داشته باشد.")
    host = parsed.hostname.rstrip(".").lower()
    if expected_host and host != expected_host.rstrip(".").lower():
        raise ValueError("تغییر میزبان در مسیر انتقال مجاز نیست.")
    port = parsed.port or 443
    if not 1 <= port <= 65535:
        raise ValueError("درگاه منبع معتبر نیست.")
    _resolve_public_addresses(host, port)
    return host


class _PinnedHTTPSConnection(http.client.HTTPSConnection):
    """Connect to a previously validated IP while retaining TLS SNI/cert checks."""

    def __init__(self, host, port, address, timeout, context):
        super().__init__(host, port=port, timeout=timeout, context=context)
        self._validated_address = address

    def connect(self):
        raw_socket = socket.create_connection(
            (self._validated_address, self.port),
            self.timeout,
            self.source_address,
        )
        try:
            self.sock = self._context.wrap_socket(
                raw_socket,
                server_hostname=self.host,
            )
        except Exception:
            raw_socket.close()
            raise


def fetch_url(url, max_bytes=2 * 1024 * 1024, timeout=20):
    if max_bytes < 1:
        raise ValueError("حداکثر اندازه پاسخ باید مثبت باشد.")

    current_url = url
    original_host = validate_public_https_url(url)
    context = ssl.create_default_context()

    for redirect_count in range(_MAX_REDIRECTS + 1):
        parsed = urlsplit(current_url)
        host = validate_public_https_url(current_url, expected_host=original_host)
        port = parsed.port or 443
        addresses = _resolve_public_addresses(host, port)
        target = parsed.path or "/"
        if parsed.query:
            target += "?" + parsed.query
        host_header = host if port == 443 else f"{host}:{port}"
        connection = _PinnedHTTPSConnection(
            host, port, addresses[0], timeout, context
        )
        try:
            connection.request(
                "GET",
                target,
                headers={
                    "Host": host_header,
                    "User-Agent": USER_AGENT,
                    "Accept": "text/html,application/pdf,*/*",
                    "Connection": "close",
                },
            )
            response = connection.getresponse()
            if response.status in _REDIRECT_CODES:
                location = response.getheader("Location")
                response.read(1024)
                if not location or redirect_count >= _MAX_REDIRECTS:
                    raise ValueError("تعداد انتقال‌های منبع بیش از حد مجاز است.")
                next_url = urljoin(current_url, location)
                validate_public_https_url(next_url, expected_host=original_host)
                current_url = next_url
                continue
            if response.status < 200 or response.status >= 300:
                raise ValueError(f"دریافت منبع با وضعیت HTTP {response.status} ناموفق بود.")
            content_length = response.getheader("Content-Length")
            if content_length:
                try:
                    if int(content_length) > max_bytes:
                        raise ValueError("حجم پاسخ منبع از حد مجاز بیشتر است.")
                except ValueError as exc:
                    if "بیشتر" in str(exc):
                        raise
            content = response.read(max_bytes + 1)
            if len(content) > max_bytes:
                raise ValueError("حجم پاسخ منبع از حد مجاز بیشتر است.")
            return content, response.getheader("Content-Type", "").lower()
        except (OSError, http.client.HTTPException, ssl.SSLError) as exc:
            raise ValueError(f"دریافت منبع مقررات ناموفق بود: {exc}") from exc
        finally:
            connection.close()

    raise ValueError("تعداد انتقال‌های منبع بیش از حد مجاز است.")
