# RFC 0005: Video latency and frame rate

Status: Draft, needs measurement before design · Platform: Windows host, Android client

## Problem

RustDesk feels slower than Moonlight/Parsec. The goal is under 50 ms from a change on the PC screen to it showing on the phone over home Wi-Fi, at 60 fps.

## First step: measure

Before changing anything, measure where the time goes:

1. Phone camera at 240 fps filming the PC monitor and the phone side by side, showing a millisecond clock on the PC. Repeat 20 times; take the median.
2. Same test with Moonlight + Sunshine on the same PC and phone, to have a target.
3. Record from the client's quality monitor: codec in use, fps, bitrate, delay, and whether the host is encoding in hardware.

## Areas to check (in this order)

| Area | Question | Where |
|---|---|---|
| Encoder | Does the host use NVENC/AMF/QSV for H.264/H.265, or VP9 in software? | `libs/scrap`, `src/server/video_service.rs`, codec preference settings |
| Encoder settings | Low-latency preset, no B-frames, small rate-control buffer? | `libs/scrap/src/common/hwcodec.rs` |
| Frame rate | Is fps capped at 30 by default? | Image quality / custom fps settings |
| Android decoder | Is MediaCodec used with `KEY_LOW_LATENCY` (API 30+)? | `libs/scrap/src/common/mediacodec.rs` |
| Rendering | How many frames are queued between decode and display? | Flutter texture path |
| Transport | Direct P2P vs relay; TCP vs UDP (KCP)? | Connection info in the session |

## Design

Written after measuring. Each change gets numbers before and after.

## Done when

Measured median latency is under 50 ms at 60 fps on home Wi-Fi, or the remaining gap to Moonlight is explained.
