use ntex::web;

#[ntex::main]
async fn main() -> std::io::Result<()> {
  web::HttpServer::new(web::App::new)
    .bind("0.0.0.0:3000")?
    .run()
    .await
}
