//! Bounded, discard-only VT input subset for the offline IME experiment.
//!
//! No time-based release of framed control payloads. Only a lone ESC may
//! announce cancellation after a delay, and its prefix is retained so a
//! delayed CSI/OSC/DCS introducer still enters quarantine.
//! This is not a general-purpose terminal parser or authenticated input.
use std::time::{Duration, Instant};

use vita_ime_input_spike::Input;

const ESC: u8 = 0x1b;
const ESC_TIMEOUT: Duration = Duration::from_millis(80);
const CSI_LIMIT: usize = 16;
const PASTE_END: &[u8] = b"\x1b[201~";

#[derive(Debug, PartialEq)]
pub enum Decoded {
    Editor(Input),
    Exit,
}

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
enum State {
    #[default]
    Ground,
    Escape,
    EscapeIntermediate,
    Csi,
    Ss3,
    Paste,
    StringControl {
        osc: bool,
        escaped: bool,
    },
}

#[derive(Default)]
pub struct Decoder {
    state: State,
    esc_since: Option<Instant>,
    csi: Vec<u8>,
    csi_discard: bool,
    paste_match: usize,
    utf8: Vec<u8>,
}

impl Decoder {
    pub fn new() -> Self {
        Self::default()
    }

    fn ground(&mut self) {
        self.state = State::Ground;
        self.esc_since = None;
        self.csi.clear();
        self.csi_discard = false;
        self.paste_match = 0;
        self.utf8.clear();
    }

    fn escape(&mut self) {
        self.ground();
        self.state = State::Escape;
        self.esc_since = Some(Instant::now());
    }

    /// A solitary ESC may cancel composition, but keep its framing prefix.
    /// CSI, paste and string-control states never expire into normal input.
    pub fn tick(&mut self) -> Vec<Decoded> {
        if self.state == State::Escape
            && self
                .esc_since
                .is_some_and(|start| start.elapsed() >= ESC_TIMEOUT)
        {
            self.esc_since = None;
            return vec![Decoded::Editor(Input::Escape)];
        }
        Vec::new()
    }

    pub fn feed(&mut self, bytes: &[u8]) -> Vec<Decoded> {
        let mut out = Vec::new();
        for &byte in bytes {
            if byte == 0x03 {
                self.ground();
                out.push(Decoded::Exit);
                // Nothing following an exit in the same chunk is actionable.
                break;
            }
            if matches!(
                self.state,
                State::Escape | State::EscapeIntermediate | State::Csi | State::Ss3
            ) && matches!(byte, 0x90 | 0x98 | 0x9b | 0x9d..=0x9f)
            {
                self.c1(byte);
                continue;
            }
            match self.state {
                State::Ground => self.text(byte, &mut out),
                State::Escape => self.after_escape(byte, &mut out),
                State::EscapeIntermediate => {
                    if byte == ESC {
                        self.escape();
                    } else if (0x30..=0x7e).contains(&byte) {
                        self.ground();
                    }
                }
                State::Csi => self.csi_byte(byte, &mut out),
                State::Ss3 => {
                    if byte == ESC {
                        self.escape();
                    } else if (0x40..=0x7e).contains(&byte) {
                        let key = if self.csi_discard {
                            None
                        } else {
                            match byte {
                                b'Q' => Some(Input::ToggleMode),
                                b'S' => Some(Input::Submit),
                                b'D' => Some(Input::Left),
                                b'C' => Some(Input::Right),
                                _ => None,
                            }
                        };
                        self.ground();
                        if let Some(key) = key {
                            out.push(Decoded::Editor(key));
                        }
                    } else {
                        self.csi_discard = true;
                    }
                }
                State::Paste => {
                    // Fixed-size prefix matcher; no payload is retained.
                    if byte == PASTE_END[self.paste_match] {
                        self.paste_match += 1;
                        if self.paste_match == PASTE_END.len() {
                            self.ground();
                        }
                    } else {
                        self.paste_match = usize::from(byte == ESC);
                    }
                }
                State::StringControl { osc, escaped } => {
                    if (osc && byte == 0x07) || (escaped && byte == b'\\') {
                        self.ground();
                    } else {
                        self.state = State::StringControl {
                            osc,
                            escaped: byte == ESC,
                        };
                    }
                }
            }
        }
        out
    }

    fn after_escape(&mut self, byte: u8, out: &mut Vec<Decoded>) {
        let announced = self.esc_since.is_none();
        self.esc_since = None;
        match byte {
            ESC => self.escape(),
            b'[' => self.state = State::Csi,
            b'O' => self.state = State::Ss3,
            b']' => {
                self.state = State::StringControl {
                    osc: true,
                    escaped: false,
                };
            }
            b'P' | b'X' | b'^' | b'_' => {
                self.state = State::StringControl {
                    osc: false,
                    escaped: false,
                };
            }
            0x20..=0x2f => self.state = State::EscapeIntermediate,
            _ => {
                self.ground();
                // After an announced standalone Esc, ordinary text can
                // resume. Control gestures are deliberately not replayed.
                if announced && (byte.is_ascii_alphanumeric() || byte >= 0xc2) {
                    self.text(byte, out);
                }
            }
        }
    }

    fn csi_byte(&mut self, byte: u8, out: &mut Vec<Decoded>) {
        if byte == ESC {
            self.escape();
            return;
        }
        if (0x40..=0x7e).contains(&byte) {
            let paste = !self.csi_discard && self.csi == b"200" && byte == b'~';
            let key = if self.csi_discard {
                None
            } else {
                match (self.csi.as_slice(), byte) {
                    (b"", b'D') => Some(Input::Left),
                    (b"", b'C') => Some(Input::Right),
                    (b"", b'Z') => Some(Input::PreviousPage),
                    (b"3", b'~') => Some(Input::Delete),
                    (b"5", b'~') => Some(Input::PreviousPage),
                    (b"6", b'~') => Some(Input::NextPage),
                    (b"12", b'~') => Some(Input::ToggleMode),
                    (b"14", b'~') => Some(Input::Submit),
                    _ => None,
                }
            };
            self.ground();
            if paste {
                self.state = State::Paste;
            } else if let Some(key) = key {
                out.push(Decoded::Editor(key));
            }
        } else if (0x20..=0x3f).contains(&byte) && self.csi.len() < CSI_LIMIT {
            if !self.csi_discard {
                self.csi.push(byte);
            }
        } else {
            // Malformed or overlong sequence: retain discard state until
            // final byte or a new ESC. No C0 control except Ctrl+C escapes.
            self.csi_discard = true;
            self.csi.clear();
        }
    }

    fn c1(&mut self, byte: u8) {
        self.ground();
        self.state = match byte {
            0x9b => State::Csi,
            0x8f => State::Ss3,
            0x9d => State::StringControl {
                osc: true,
                escaped: false,
            },
            0x90 | 0x98 | 0x9e | 0x9f => State::StringControl {
                osc: false,
                escaped: false,
            },
            _ => State::Ground,
        };
    }

    fn recover_utf8(&mut self, out: &mut Vec<Decoded>) {
        // An invalid scalar can contain a raw C1 introducer. Restore its
        // framing before dispatching the next byte from the stream.
        let pending = std::mem::take(&mut self.utf8);
        if let Some(i) = pending
            .iter()
            .position(|b| matches!(b, 0x8f | 0x90 | 0x98 | 0x9b | 0x9d..=0x9f))
        {
            self.c1(pending[i]);
            out.extend(self.feed(&pending[i + 1..]));
        }
    }

    fn text(&mut self, byte: u8, out: &mut Vec<Decoded>) {
        if !self.utf8.is_empty() {
            if (0x80..=0xbf).contains(&byte) {
                self.utf8.push(byte);
                match std::str::from_utf8(&self.utf8) {
                    Ok(text) => {
                        let ch = text.chars().next().expect("nonempty UTF-8");
                        self.utf8.clear();
                        if ('\u{80}'..='\u{9f}').contains(&ch) {
                            self.c1(ch as u8);
                        } else {
                            out.push(Decoded::Editor(Input::Char(ch)));
                        }
                    }
                    Err(err) if err.error_len().is_some() || self.utf8.len() >= 4 => {
                        self.recover_utf8(out);
                    }
                    Err(_) => {}
                }
                return;
            }
            self.recover_utf8(out);
            if self.state != State::Ground {
                out.extend(self.feed(&[byte]));
                return;
            }
        }
        let key = match byte {
            ESC => {
                self.escape();
                None
            }
            0x80..=0x9f => {
                self.c1(byte);
                None
            }
            0xc2..=0xf4 => {
                self.utf8.push(byte);
                None
            }
            0x04 => Some(Input::Submit),
            0x07 => Some(Input::Escape),
            0x00 => Some(Input::ToggleMode),
            0x08 | 0x7f => Some(Input::Backspace),
            b'\r' | b'\n' => Some(Input::Enter),
            b'\t' => Some(Input::NextPage),
            b' ' => Some(Input::Space),
            0x21..=0x7e => Some(Input::Char(char::from(byte))),
            _ => None,
        };
        if let Some(key) = key {
            out.push(Decoded::Editor(key));
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn key(input: Input) -> Vec<Decoded> {
        vec![Decoded::Editor(input)]
    }

    #[test]
    fn fragmented_utf8_recovers_on_valid_key() {
        let mut d = Decoder::new();
        assert!(d.feed(&[0xe4, 0xbd]).is_empty());
        assert_eq!(d.feed(&[0xa0]), key(Input::Char('你')));
        assert!(d.feed(&[0xe4]).is_empty());
        assert_eq!(d.feed(b"x"), key(Input::Char('x')));
        assert!(d.feed(&[0xe4]).is_empty());
        assert_eq!(d.feed(b"\x04"), key(Input::Submit));
        assert!(d.feed(&[0xe4]).is_empty());
        assert_eq!(d.feed(b"\x7f"), key(Input::Backspace));
    }

    #[test]
    fn delayed_paste_prefix_and_payload_remain_quarantined() {
        let mut d = Decoder::new();
        assert!(d.feed(b"\x1b[200").is_empty());
        assert!(d.tick().is_empty());
        assert!(d.feed(b"~!\x04").is_empty());
        assert!(d.tick().is_empty());
        assert!(d.feed(b"!\x04").is_empty());
        assert!(d.feed(b"\x1b[201~").is_empty());
        assert_eq!(d.feed(b"x"), key(Input::Char('x')));
    }

    #[test]
    fn lone_escape_announces_once_but_retains_delayed_introducer() {
        let mut d = Decoder::new();
        assert!(d.feed(b"\x1b").is_empty());
        d.esc_since = Some(Instant::now() - ESC_TIMEOUT);
        assert_eq!(d.tick(), key(Input::Escape));
        assert!(d.tick().is_empty());
        assert!(d.feed(b"[200~!\x04\x1b[201~").is_empty());
        assert_eq!(d.feed(b"x"), key(Input::Char('x')));
    }

    #[test]
    fn oversized_paste_has_fixed_state_and_exit_priority() {
        let mut d = Decoder::new();
        assert!(d.feed(b"\x1b[200~").is_empty());
        assert!(d.feed(&[b'!'; 512]).is_empty());
        for _ in 0..256 {
            assert!(d.feed(&[b'A'; 512]).is_empty());
        }
        assert_eq!(d.state, State::Paste);
        assert!(d.paste_match < PASTE_END.len());
        assert_eq!(d.feed(b"\x03!\x04"), vec![Decoded::Exit]);
        assert_eq!(d.state, State::Ground);
    }

    #[test]
    fn delayed_unknown_csi_cannot_submit_or_insert() {
        let mut d = Decoder::new();
        assert!(d.feed(b"\x1b[199").is_empty());
        assert!(d.tick().is_empty());
        assert!(d.feed(b"999999999999999999\x04").is_empty());
        assert!(d.csi.len() <= CSI_LIMIT);
        assert!(d.tick().is_empty());
        assert!(d.feed(b"~").is_empty());
        assert_eq!(d.feed(b"x"), key(Input::Char('x')));
    }

    #[test]
    fn escape_inside_unknown_csi_restarts_framing() {
        let mut d = Decoder::new();
        assert!(d.feed(b"\x1b[?\x1b[200~!\x04\x1b[201~").is_empty());
        assert_eq!(d.feed(b"x"), key(Input::Char('x')));
    }

    #[test]
    fn osc_dcs_and_other_string_payloads_never_become_keys() {
        for prefix in [b"\x1b]".as_slice(), b"\x1bP", b"\x1bX", b"\x1b^", b"\x1b_"] {
            let mut d = Decoder::new();
            assert!(d.feed(prefix).is_empty());
            assert!(d.feed(b"payload!\x04").is_empty());
            assert!(d.tick().is_empty());
            assert!(d.feed(b"\x1b").is_empty());
            assert!(d.feed(b"\\").is_empty());
            assert_eq!(d.feed(b"x"), key(Input::Char('x')));
        }
        let mut d = Decoder::new();
        assert!(d.feed(b"\x1b]text\x04\x07").is_empty());
        assert_eq!(d.feed(b"x"), key(Input::Char('x')));
        assert!(d.feed(b"\x1bPtext").is_empty());
        assert_eq!(d.feed(b"\x03"), vec![Decoded::Exit]);
    }

    #[test]
    fn c1_control_introducers_are_not_printable_payload() {
        let mut d = Decoder::new();
        assert!(d.feed(b"\x9b200~!\x04\x1b[201~").is_empty());
        assert!(d.feed(b"\xc2\x9dpayload\x04\x1b\\").is_empty());
        assert_eq!(d.feed(b"x"), key(Input::Char('x')));
    }

    #[test]
    fn paste_frame_survives_interrupted_prefixes() {
        for prefix in [
            b"\xe1".as_slice(),
            b"\xe0",
            b"\x1b",
            b"\x1b[",
            b"\x1bO",
            b"\x1b(",
        ] {
            let mut d = Decoder::new();
            assert!(d.feed(prefix).is_empty());
            assert!(d.feed(b"\x9b").is_empty());
            assert!(d.feed(b"200~").is_empty());
            assert_eq!(d.state, State::Paste);
            assert!(d.feed(PASTE_END).is_empty());
            assert_eq!(d.state, State::Ground);
        }
    }

    #[test]
    fn supported_keys_and_cancel() {
        let mut d = Decoder::new();
        assert_eq!(d.feed(b"\x1b[D"), key(Input::Left));
        assert_eq!(d.feed(b"\x1b[3~"), key(Input::Delete));
        assert_eq!(d.feed(b"\x1bOS"), key(Input::Submit));
        assert_eq!(d.feed(b"\x1bOQ"), key(Input::ToggleMode));
        assert_eq!(d.feed(b"\x07"), key(Input::Escape));
        assert_eq!(
            d.feed(b"\r\r"),
            vec![Decoded::Editor(Input::Enter), Decoded::Editor(Input::Enter)]
        );
    }

    #[test]
    fn every_paste_split_point_preserves_framing() {
        let bytes = b"\x1b[200~!\x04\x1b[201~";
        for split in 0..=bytes.len() {
            let mut d = Decoder::new();
            assert!(d.feed(&bytes[..split]).is_empty());
            assert!(d.tick().is_empty());
            assert!(d.feed(&bytes[split..]).is_empty());
            assert_eq!(d.feed(b"x"), key(Input::Char('x')));
        }
    }
}
