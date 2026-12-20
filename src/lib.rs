use axum::{
    Form, Router,
    extract::rejection::FormRejection,
    http::StatusCode,
    routing::{get, post},
};
use serde::Deserialize;
use tokio::net::TcpListener;
pub mod configuration;

#[derive(Deserialize)]
#[allow(dead_code)]
struct FormData {
    email: String,
    name: String,
}

async fn health_check() -> StatusCode {
    StatusCode::OK
}

async fn subscribe(form: Result<Form<FormData>, FormRejection>) -> StatusCode {
    match form {
        Ok(Form(_form)) => StatusCode::OK,
        Err(_) => StatusCode::BAD_REQUEST,
    }
}

pub async fn run(listener: TcpListener) -> std::io::Result<()> {
    let app = Router::new()
        .route("/health_check", get(health_check))
        .route("/subscriptions", post(subscribe));
    axum::serve(listener, app).await
}
