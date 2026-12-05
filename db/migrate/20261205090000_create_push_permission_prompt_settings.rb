# frozen_string_literal: true

# The app's "allow notifications" pop-up, edited by developers in Advanced
# settings. One row; until it is first saved the model's defaults are served.
class CreatePushPermissionPromptSettings < ActiveRecord::Migration[8.1]
  def change
    create_table :push_permission_prompt_settings do |t|
      t.boolean :singleton_guard, null: false, default: true, index: { unique: true }
      t.boolean :show_prompt, null: false, default: true
      t.string :title_en, null: false
      t.string :title_ur, null: false
      t.text :body_en, null: false
      t.text :body_ur, null: false
      t.references :updated_by, foreign_key: { to_table: :users }
      t.timestamps
    end
  end
end
