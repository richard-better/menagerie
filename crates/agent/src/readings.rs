//! `GET /readings`: the rows the machine's plugins have for the apps to show,
//! and the plugins themselves for Settings.

use axum::extract::State;
use axum::response::Json;
use menagerie_protocol::CustomReadings;

use crate::plugins::Plugins;

/// The version of the answer.
const VERSION: u32 = 1;

pub async fn answer(State(plugins): State<Plugins>) -> Json<CustomReadings> {
    Json(CustomReadings {
        version: VERSION,
        readings: plugins.readings(),
        plugins: plugins.list(),
    })
}
