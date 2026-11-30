# frozen_string_literal: true

require 'rails_helper'

# Active Storage's default routes are off (config.active_storage.draw_routes):
# its open direct-upload endpoint let anyone create a blob and get an upload URL.
RSpec.describe 'Active Storage routes', type: :request do
  it 'does not offer the open direct-upload endpoint' do
    expect do
      post '/rails/active_storage/direct_uploads',
           params: { blob: { filename: 'probe.txt', byte_size: 5, checksum: Digest::MD5.base64digest('hello'),
                             content_type: 'text/plain' } }.to_json,
           headers: { 'CONTENT_TYPE' => 'application/json' }
    end.not_to change(ActiveStorage::Blob, :count)

    expect(response).to have_http_status(:not_found)
  end

  it 'still serves a file through its signed, expiring proxy link' do
    blob = ActiveStorage::Blob.create_and_upload!(io: StringIO.new('hello'), filename: 'note.txt',
                                                  content_type: 'text/plain')

    get Rails.application.routes.url_helpers.rails_service_blob_proxy_path(
      blob.signed_id(expires_in: 5.minutes), blob.filename, only_path: true
    )

    expect(response).to have_http_status(:ok)
    expect(response.body).to eq('hello')
  end
end
