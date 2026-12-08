use aws_lc_rs::hmac;
use base64::Engine;

pub const PORT: u16 = 3478;

pub fn secret() -> Vec<u8> {
    rand::random::<[u8; 32]>().to_vec()
}

pub fn credential(secret: &[u8], username: &str) -> String {
    let key = hmac::Key::new(hmac::HMAC_SHA1_FOR_LEGACY_USE_ONLY, secret);
    base64::engine::general_purpose::STANDARD.encode(hmac::sign(&key, username.as_bytes()).as_ref())
}
