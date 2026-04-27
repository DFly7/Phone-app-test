"""Call endpoints — trigger VoIP push and WebSocket call session."""

from typing import Any, cast

import jwt
from fastapi import APIRouter, Depends, HTTPException, WebSocket

from app.core.auth import AuthenticatedClient, _get_jwk_manager, get_authenticated_client
from app.schemas.call import CallTriggerResponse, DeviceTokenUpdate
from app.services.apns import send_voip_push
from app.services.call_session import CallSessionManager

router = APIRouter(prefix="/call", tags=["call"])


@router.patch("/device-tokens")
async def update_device_tokens(
    payload: DeviceTokenUpdate,
    auth: AuthenticatedClient = Depends(get_authenticated_client),
) -> dict:
    """Store APNs and/or VoIP push tokens for the authenticated user."""
    user_id = auth.payload["sub"]
    changes = payload.model_dump(exclude_none=True)
    if not changes:
        raise HTTPException(status_code=422, detail="No token fields provided.")
    await auth.client.table("profiles").update(changes).eq("id", user_id).execute()
    return {"status": "ok"}


@router.post("/trigger", response_model=CallTriggerResponse)
async def trigger_call(
    auth: AuthenticatedClient = Depends(get_authenticated_client),
) -> CallTriggerResponse:
    """Send a VoIP push to the authenticated user's device to start a call."""
    user_id = auth.payload["sub"]
    res = await (
        auth.client.table("profiles").select("apns_voip_token").eq("id", user_id).limit(1).execute()
    )
    rows: list[dict[str, Any]] = cast(list[dict[str, Any]], res.data or [])
    if not rows or not rows[0].get("apns_voip_token"):
        raise HTTPException(status_code=400, detail="No VoIP token registered for this user.")

    token: str = rows[0]["apns_voip_token"]
    success = await send_voip_push(token, payload={"aps": {}, "user_id": user_id})
    if not success:
        raise HTTPException(status_code=502, detail="Failed to send VoIP push.")

    return CallTriggerResponse(status="push_sent")


@router.websocket("/ws")
async def call_websocket(ws: WebSocket, token: str = ""):
    """WebSocket endpoint for a live AI call session.

    Connect with: ws://host/api/v1/call/ws?token=<JWT>

    JWT verification uses _get_jwk_manager() (the same AsyncJWKSManager used by
    verify_jwt) to validate the Supabase-issued JWT from the query parameter.
    Depends() cannot be used in WebSocket handlers, so we call the JWKS manager
    directly and mirror the decode logic from verify_jwt().
    """
    if not token:
        await ws.close(code=4001, reason="Missing token")
        return

    try:
        header = jwt.get_unverified_header(token)
        kid = header["kid"]
        public_key = await _get_jwk_manager().get_public_key(kid)
        payload = jwt.decode(
            token,
            public_key,
            algorithms=["RS256", "ES256"],
            audience="authenticated",
        )
        user_id = payload.get("sub", "unknown")
    except Exception:
        await ws.close(code=4001, reason="Invalid token")
        return

    await ws.accept()
    session = CallSessionManager(ws, user_id=user_id)
    await session.run()
