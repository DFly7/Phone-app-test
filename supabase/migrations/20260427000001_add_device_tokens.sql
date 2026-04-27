-- Add device token columns for push notifications (APNs + VoIP).
ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS apns_device_token text,
  ADD COLUMN IF NOT EXISTS apns_voip_token text;

-- Users can update their own token columns.
-- The existing RLS policy on profiles already allows owner updates;
-- this ensures the new columns are included in those updates.
COMMENT ON COLUMN public.profiles.apns_device_token IS 'Standard APNs push token (hex)';
COMMENT ON COLUMN public.profiles.apns_voip_token IS 'PushKit VoIP push token (hex)';
