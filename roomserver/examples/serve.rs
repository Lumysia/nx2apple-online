use std::net::SocketAddr;

#[tokio::main]
async fn main() {
    env_logger::Builder::from_env(env_logger::Env::default().default_filter_or("info")).init();
    let listen: SocketAddr = std::env::args().nth(1).unwrap_or_else(|| "127.0.0.1:0".into()).parse().expect("listen address");
    let title = roomserver::titles::ALL.first().expect("a title");
    let local = roomserver::start(listen, title).await.expect("start");
    println!("{}", local.port());
    tokio::signal::ctrl_c().await.ok();
}
