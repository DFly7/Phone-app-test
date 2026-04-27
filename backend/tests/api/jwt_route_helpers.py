"""Shared JWT mock data and dependency overrides for API route tests."""

FAKE_USER_ID = "00000000-0000-0000-0000-000000000001"
FAKE_TOKEN = "mock.jwt.token"

MOCK_AUTH_DATA = {
    "token": FAKE_TOKEN,
    "payload": {
        "sub": FAKE_USER_ID,
        "email": "test@example.com",
        "aud": "authenticated",
        "role": "authenticated",
    },
}


def override_verify_jwt() -> dict:
    return MOCK_AUTH_DATA
