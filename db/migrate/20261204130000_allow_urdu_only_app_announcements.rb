# frozen_string_literal: true

# A staff message may be written in English, Urdu or both, so `body_en` is no
# longer required on its own; one of the two still is.
class AllowUrduOnlyAppAnnouncements < ActiveRecord::Migration[8.1]
  def change
    change_column_null :app_announcements, :body_en, true
    add_check_constraint :app_announcements, 'body_en IS NOT NULL OR body_ur IS NOT NULL',
                         name: 'app_announcements_have_a_message'
  end
end
