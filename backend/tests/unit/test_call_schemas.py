import pytest

from app.schemas.call import CallTriggerResponse, DeviceTokenUpdate
from app.services.llm import get_llm_provider
from app.services.stt import get_stt_provider
from app.services.tts import get_tts_provider


def test_device_token_update_accepts_partial():
    payload = DeviceTokenUpdate(apns_voip_token="abc123")
    assert payload.apns_voip_token == "abc123"
    assert payload.apns_device_token is None


def test_device_token_update_accepts_both():
    payload = DeviceTokenUpdate(apns_device_token="token1", apns_voip_token="token2")
    assert payload.apns_device_token == "token1"
    assert payload.apns_voip_token == "token2"


def test_call_trigger_response():
    resp = CallTriggerResponse(status="push_sent")
    assert resp.status == "push_sent"
    assert resp.detail is None


def test_llm_provider_raises_on_unknown():
    with pytest.raises(ValueError, match="Unknown LLM provider"):
        get_llm_provider("unknown_provider")


def test_tts_provider_raises_on_unknown():
    with pytest.raises(ValueError, match="Unknown TTS provider"):
        get_tts_provider("unknown_provider")


def test_stt_provider_raises_on_unknown():
    with pytest.raises(ValueError, match="Unknown STT provider"):
        get_stt_provider("unknown_provider")
