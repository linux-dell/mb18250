# Audio

Tested on Fedora 45 with GNOME 51.

## 3.5 mm jack

| Device | Tested with | Result |
|---|---|---|
| Headphones, TRS | Sony 1000X THE COLLEXION (WH-1000XX) | Work |
| Headset, TRRS | JBL Tune 110 | Microphone and play button work |
| Microphone, TRS, stereo | Sony ECM-LV1 | No input until set up by hand. [Details](#trs-microphone) |
| Microphone, TRS, mono | DJI Lavalier Mic | No input until set up by hand. [Details](#trs-microphone) |

## TRS microphone

**Problem:** a microphone with a three-pole (TRS) plug is taken for headphones, so there is
no input from it.

**Cause:** the audio chip (Cirrus Logic CS42L43) detects the kind of plug by itself, and
treats every three-pole plug as headphones. Its Linux driver can be told the plug type by
hand, and the system's audio setup records the jack microphone in mono from the headset
pin, so a few settings need to change.

**Workaround:** plug in the microphone, then run these as your own user (no `sudo`). Tested
with the two microphones above:

```sh
# Treat the plug as a microphone. Also powers it (plug-in power)
amixer -D hw:sofsoundwire cset "iface=MIXER,name='cs42l43 Jack Override'" Microphone
sleep 1
# Record the left channel from the tip instead of the headset pin
amixer -D hw:sofsoundwire cset "iface=MIXER,name='cs42l43 ADC1 Input'" IN2
# Send the right channel (ring) as the second channel instead of a copy of the first
amixer -D hw:sofsoundwire cset "iface=MIXER,name='cs42l43 DP2TX2 Input'" 'Decimator 2'
# More analogue gain, no extra digital gain: less noise
amixer -D hw:sofsoundwire cset "iface=MIXER,name='cs42l43 ADC Volume'" 4,4
amixer -D hw:sofsoundwire cset "iface=MIXER,name='cs42l43 Decimator 1 Volume'" 128
amixer -D hw:sofsoundwire cset "iface=MIXER,name='cs42l43 Decimator 2 Volume'" 128
```

The order matters: once the plug is set to microphone, the system turns on the jack
microphone and resets the input and channel settings, so they have to come after it.

Repeat it every time you plug the microphone in: unplugging resets the plug type. Don't run
it with headphones plugged in, as it puts the microphone power on the headphone pins.

A device that brings its own power, such as a line output, may need `Line-In` instead of
`Microphone`, which gives no power. Not tested.

> [!NOTE]
> The card name (`sofsoundwire`) and the settings come from the system's audio setup
> (alsa-ucm-conf 1.2.16).
>
> Last checked on 2026-12-25.
