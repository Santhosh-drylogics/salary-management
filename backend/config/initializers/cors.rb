# Allow the React SPA to call the API. Configure origins via CORS_ORIGINS
# (comma separated); defaults to the Vite dev server.
Rails.application.config.middleware.insert_before 0, Rack::Cors do
  allow do
    origins(*ENV.fetch("CORS_ORIGINS", "http://localhost:5173,http://127.0.0.1:5173").split(","))
    resource "/api/*",
      headers: :any,
      methods: %i[get post put patch delete options head],
      expose: %w[Content-Disposition]
  end
end
