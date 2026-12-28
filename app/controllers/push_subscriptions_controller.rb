class PushSubscriptionsController < ApplicationController
  def create
    subscription = PushSubscription.find_or_initialize_by(endpoint: subscription_params[:endpoint])
    subscription.assign_attributes(
      user: Current.user,
      session: Current.session,
      p256dh_key: subscription_params[:p256dh_key],
      auth_key: subscription_params[:auth_key],
      user_agent: Device.agent_of(request),
      locale: accept_language_locale
    )

    if subscription.save
      Current.session.push_subscriptions.where.not(id: subscription.id).destroy_all
      head :created
    else
      head :unprocessable_entity
    end
  rescue ActiveRecord::RecordNotUnique
    retry
  end

  def destroy
    Current.user.push_subscriptions.where(endpoint: subscription_params[:endpoint]).destroy_all
    head :no_content
  end

  private

  def subscription_params
    params.require(:push_subscription).permit(:endpoint, :p256dh_key, :auth_key)
  end
end
