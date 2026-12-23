//! `GET /fleet/{phone}`: this machine's fleet file, for an iPhone paired with
//! the Mac app here, and `GET /plugins/{phone}`: the choices turned on here. The app lists its phones in a file of its own, each with
//! the key they share. The answer is sealed with that key, for that one
//! request, so a network that poses as this Mac cannot hand a phone a fleet of
//! its own making.

use std::path::{Path, PathBuf};

use axum::extract::{Path as Param, Query, State};
use axum::http::{StatusCode, header};
use axum::response::{IntoResponse, Response};
use chacha20poly1305::aead::{Aead, OsRng, Payload};
use chacha20poly1305::{AeadCore, ChaCha20Poly1305, KeyInit};
use serde::Deserialize;

#[derive(Deserialize)]
struct Phone {
    id: String,
    key: [u8; 32],
    /// The fleet file the phone follows.
    fleet: PathBuf,
}

#[derive(Deserialize)]
pub struct Request {
    /// Made up by the phone for this request, so an old answer does not pass
    /// for a new one.
    nonce: String,
}

/// Where the Mac app lists the phones paired with it.
pub fn phones_file() -> PathBuf {
    crate::state::folder().join("phones.json")
}

pub async fn answer(
    State(phones): State<PathBuf>,
    Param(id): Param<String>,
    Query(request): Query<Request>,
) -> Response {
    respond(sealed(&phones, &id, "fleet", &request.nonce, |phone| {
        std::fs::read(&phone.fleet).ok()
    }))
}

/// Where the owner's plugins are, and what is turned on.
#[derive(Clone)]
pub struct Sources {
    pub phones: PathBuf,
    pub plugins: PathBuf,
    pub approvals: PathBuf,
}

pub async fn plugins(
    State(from): State<Sources>,
    Param(id): Param<String>,
    Query(request): Query<Request>,
) -> Response {
    // Telling what is on reads every file the plugins have.
    let body = tokio::task::spawn_blocking(move || {
        sealed(&from.phones, &id, "plugins", &request.nonce, |_| {
            crate::plugins::choices(&from.plugins, &from.approvals).ok()
        })
    });
    respond(body.await.ok().flatten())
}

fn respond(body: Option<Vec<u8>>) -> Response {
    match body {
        Some(body) => ([(header::CONTENT_TYPE, "application/octet-stream")], body).into_response(),
        None => (StatusCode::NOT_FOUND, "no such phone\n").into_response(),
    }
}

/// Read afresh each time: a phone removed in the app gets nothing more.
fn sealed(
    phones: &Path,
    id: &str,
    what: &str,
    nonce: &str,
    content: impl FnOnce(&Phone) -> Option<Vec<u8>>,
) -> Option<Vec<u8>> {
    let phones: Vec<Phone> = serde_json::from_slice(&std::fs::read(phones).ok()?).ok()?;
    let phone = phones.into_iter().find(|phone| phone.id == id)?;
    let content = content(&phone)?;
    let purpose = format!("menagerie {what} {id} {nonce}");
    let once = ChaCha20Poly1305::generate_nonce(&mut OsRng);
    let body = ChaCha20Poly1305::new(&phone.key.into())
        .encrypt(
            &once,
            Payload {
                msg: &content,
                aad: purpose.as_bytes(),
            },
        )
        .ok()?;
    Some([once.as_slice(), &body].concat())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_paired_phone_reads_the_fleet_file_with_its_own_key() {
        let dir = tempfile::tempdir().unwrap();
        let (phones, fleet) = (
            dir.path().join("phones.json"),
            dir.path().join("fleet.yaml"),
        );
        std::fs::write(&fleet, "version: 1\n").unwrap();
        let list = serde_json::json!([
            { "id": "a", "key": vec![7; 32], "fleet": &fleet, "name": "phone" }
        ]);
        std::fs::write(&phones, list.to_string()).unwrap();

        let sealed = |id: &str, nonce: &str| {
            sealed(&phones, id, "fleet", nonce, |phone| {
                std::fs::read(&phone.fleet).ok()
            })
        };
        let body = sealed("a", "n1").unwrap();
        let open = |key: u8, purpose: &str| {
            let (once, msg) = body.split_at(12);
            ChaCha20Poly1305::new(&[key; 32].into())
                .decrypt(
                    once.into(),
                    Payload {
                        msg,
                        aad: purpose.as_bytes(),
                    },
                )
                .ok()
        };
        assert_eq!(open(7, "menagerie fleet a n1").unwrap(), b"version: 1\n");
        assert!(open(8, "menagerie fleet a n1").is_none(), "another key");
        assert!(open(7, "menagerie fleet a n2").is_none(), "an old answer");

        assert!(open(7, "menagerie plugins a n1").is_none(), "another thing");

        assert!(sealed("b", "n1").is_none());
        std::fs::write(&phones, "[]").unwrap();
        assert!(sealed("a", "n1").is_none(), "removed in the app");
    }
}
