class AllowPushSubscriptionsWithoutKeys < ActiveRecord::Migration[8.1]
  def change
    change_column_null :push_subscriptions, :p256dh_key, true
    change_column_null :push_subscriptions, :auth_key, true
  end
end
