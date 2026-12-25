class AndroidAdditionsController < ActionController::API
  rate_limit to: 30, within: 10.minutes

  def create
    tester = AndroidTester.find_by_token_for(:adding, params[:token])
    head tester&.add!(tester.email_address) ? :no_content : :not_found
  end
end
