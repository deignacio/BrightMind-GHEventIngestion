endpoint_url = ENV["AWS_ENDPOINT_URL"].presence

s3_client_config = { region: ENV.fetch("AWS_REGION", "us-east-1") }

if endpoint_url
  s3_client_config[:endpoint] = endpoint_url
  s3_client_config[:force_path_style] = true
  s3_client_config[:credentials] = Aws::Credentials.new(
    ENV.fetch("AWS_ACCESS_KEY_ID", "test"),
    ENV.fetch("AWS_SECRET_ACCESS_KEY", "test")
  )

  S3_CLIENT = Aws::S3::Client.new(**s3_client_config)

  [ENV.fetch("S3_EVENTS_BUCKET"), ENV.fetch("S3_ASSETS_BUCKET")].each do |bucket|
    S3_CLIENT.create_bucket(bucket: bucket)
  rescue Aws::S3::Errors::BucketAlreadyOwnedByYou, Aws::S3::Errors::BucketAlreadyExists
    nil
  rescue => e
    Rails.logger.warn "S3 bucket setup failed for #{bucket}: #{e.message}"
  end
else
  S3_CLIENT = Aws::S3::Client.new(**s3_client_config)
end
