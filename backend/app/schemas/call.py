from pydantic import BaseModel, Field


class DeviceTokenUpdate(BaseModel):
    apns_device_token: str | None = Field(None, max_length=200)
    apns_voip_token: str | None = Field(None, max_length=200)


class CallTriggerResponse(BaseModel):
    status: str
    detail: str | None = None
