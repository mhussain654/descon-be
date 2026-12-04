# frozen_string_literal: true

# The language the app is shown in on that phone, so a push uses the same one.
class AddLocaleToCandidatePushDevices < ActiveRecord::Migration[8.1]
  def change
    add_column :candidate_push_devices, :locale, :string
  end
end
