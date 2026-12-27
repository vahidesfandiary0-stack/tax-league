import socket
from types import SimpleNamespace
from unittest.mock import Mock

import pytest

from apps.regulations.services.safe_fetch import (
    _PinnedHTTPSConnection,
    _resolve_public_addresses,
    validate_public_https_url,
)


def test_dns_resolution_rejects_mixed_public_and_private_addresses(monkeypatch):
    monkeypatch.setattr(
        socket,
        "getaddrinfo",
        lambda *args, **kwargs: [
            (socket.AF_INET, socket.SOCK_STREAM, 6, "", ("8.8.8.8", 443)),
            (socket.AF_INET, socket.SOCK_STREAM, 6, "", ("127.0.0.1", 443)),
        ],
    )

    with pytest.raises(ValueError, match="شبکه داخلی"):
        _resolve_public_addresses("laws.example.gov.ir", 443)


def test_pinned_connection_uses_validated_ip_but_preserves_tls_hostname(monkeypatch):
    raw_socket = Mock()
    tls_socket = Mock()
    tls_context = SimpleNamespace(wrap_socket=Mock(return_value=tls_socket))
    calls = {}
    
    def fake_create_connection(address, timeout, source_address):
        calls["address"] = address
        calls["timeout"] = timeout
        return raw_socket

    monkeypatch.setattr(socket, "create_connection", fake_create_connection)
    connection = _PinnedHTTPSConnection(
        "laws.example.gov.ir",
        443,
        "8.8.8.8",
        7,
        tls_context,
    )

    connection.connect()

    assert calls["address"] == ("8.8.8.8", 443)
    assert calls["timeout"] == 7
    tls_context.wrap_socket.assert_called_once_with(
        raw_socket,
        server_hostname="laws.example.gov.ir",
    )
    assert connection.sock is tls_socket


def test_url_validation_rejects_host_change_and_non_https():
    with pytest.raises(ValueError, match="HTTPS"):
        validate_public_https_url("http://laws.example.gov.ir/file.pdf")

    with pytest.raises(ValueError, match="تغییر میزبان"):
        validate_public_https_url(
            "https://attacker.example/file.pdf",
            expected_host="laws.example.gov.ir",
        )
