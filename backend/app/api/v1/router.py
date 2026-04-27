"""Aggregate v1 routes.

Route handler convention — async def
--------------------------------------
All handlers that touch Supabase use ``async def`` and ``await`` every
``.execute()`` call.  The project uses ``acreate_client`` (the async Supabase
client), so the event loop is never blocked by database I/O.

Router organisation — inline routes vs feature sub-routers
-----------------------------------------------------------
Simple utility endpoints (``/ping``, ``/secure-test``, ``/me/profile``) live
here inline so the file doubles as a quick reference for common patterns.

For any non-trivial feature — multiple endpoints, its own service layer, or
its own tests — create a dedicated sub-router file and mount it with
``api_router.include_router(...)``.
"""

from fastapi import APIRouter, Depends, HTTPException

from app.api.v1.call import router as call_router
from app.core.auth import AuthenticatedClient, get_authenticated_client, verify_jwt
from app.schemas.profile import ProfileOut, ProfileUpdate

api_router = APIRouter()
api_router.include_router(call_router)


@api_router.get("/ping")
def ping() -> dict:
    return {"ok": True}


@api_router.get("/secure-test")
async def secure_test(auth_data: dict = Depends(verify_jwt)) -> dict:
    return {
        "message": "Token valid",
        "user_id": auth_data["payload"].get("sub"),
    }


@api_router.get("/me/profile", response_model=ProfileOut)
async def get_my_profile(
    auth: AuthenticatedClient = Depends(get_authenticated_client),
) -> ProfileOut:
    """Load the signed-in user's row from `public.profiles`."""
    user_id = auth.payload["sub"]
    res = await (
        auth.client.table("profiles")
        .select("id, display_name, avatar_url, created_at")
        .eq("id", user_id)
        .limit(1)
        .execute()
    )
    rows = res.data or []
    if not rows:
        raise HTTPException(
            status_code=404,
            detail=(
                "No profile row found. Run migrations and sign up again, or run "
                "supabase db reset locally."
            ),
        )
    return ProfileOut.model_validate(rows[0])


@api_router.patch("/me/profile", response_model=ProfileOut)
async def update_my_profile(
    payload: ProfileUpdate,
    auth: AuthenticatedClient = Depends(get_authenticated_client),
) -> ProfileOut:
    """Partially update the signed-in user's profile (PATCH semantics)."""
    user_id = auth.payload["sub"]
    changes = payload.model_dump(exclude_none=True)
    if not changes:
        raise HTTPException(
            status_code=422,
            detail="Request body must include at least one field to update.",
        )
    res = await auth.client.table("profiles").update(changes).eq("id", user_id).execute()
    rows = res.data or []
    if not rows:
        raise HTTPException(status_code=404, detail="Profile not found.")
    return ProfileOut.model_validate(rows[0])
