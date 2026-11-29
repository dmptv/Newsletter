use axum::{Router, http::StatusCode, routing::get};
use tokio::net::TcpListener;

async fn health_check() -> StatusCode {
    StatusCode::OK
}

pub async fn run(listener: TcpListener) -> std::io::Result<()> {
    let app = Router::new().route("/health_check", get(health_check));
    axum::serve(listener, app).await
}
