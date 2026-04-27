import time

import httpx
import jwt

from app.core.config import get_settings
from app.logging_config import get_logger

logger = get_logger(__name__)

_apns_token: str | None = None
_apns_token_expiry: float = 0


def _get_apns_auth_token() -> str:
    """Generate or reuse a short-lived APNs JWT (valid ~50 minutes)."""
    global _apns_token, _apns_token_expiry
    now = time.time()
    if _apns_token and now < _apns_token_expiry:
        return _apns_token

    settings = get_settings()
    if not settings.apns_key_path or not settings.apns_key_id or not settings.apns_team_id:
        raise ValueError(
            "APNs credentials not configured (APNS_KEY_PATH, APNS_KEY_ID, APNS_TEAM_ID)"
        )

    try:
        with open(settings.apns_key_path) as f:
            private_key = f.read()
    except FileNotFoundError as err:
        raise ValueError(f"APNs key file not found: {settings.apns_key_path}") from err

    token = jwt.encode(
        {"iss": settings.apns_team_id, "iat": int(now)},
        private_key,
        algorithm="ES256",
        headers={"kid": settings.apns_key_id},
    )
    _apns_token = token
    _apns_token_expiry = now + 3000  # refresh before 60-min expiry
    return token


async def send_voip_push(device_token: str, payload: dict | None = None) -> bool:
    """Send a VoIP push notification via APNs HTTP/2."""
    settings = get_settings()
    if not settings.app_bundle_id:
        raise ValueError("APP_BUNDLE_ID not configured")

    # Use sandbox for development, production for release
    host = (
        "https://api.sandbox.push.apple.com"
        if settings.apns_use_sandbox
        else "https://api.push.apple.com"
    )
    url = f"{host}/3/device/{device_token}"

    apns_payload = payload or {"aps": {}, "type": "call"}
    headers = {
        "authorization": f"bearer {_get_apns_auth_token()}",
        "apns-topic": f"{settings.app_bundle_id}.voip",
        "apns-push-type": "voip",
        "apns-priority": "10",
        "apns-expiration": "0",
    }

    try:
        async with httpx.AsyncClient(http2=True) as client:
            resp = await client.post(url, json=apns_payload, headers=headers)
    except httpx.HTTPError as exc:
        logger.error("voip_push_http_error", error=str(exc), device_token=device_token[:8])
        return False

    if resp.status_code == 200:
        logger.info("voip_push_sent", device_token=device_token[:8])
        return True
    else:
        logger.error(
            "voip_push_failed",
            status=resp.status_code,
            body=resp.text,
            device_token=device_token[:8],
        )
        return False
