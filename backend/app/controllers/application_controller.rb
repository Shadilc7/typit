class ApplicationController < ActionController::API
  private

  def authenticate_user!
    scheme, token = request.headers['Authorization'].to_s.split(' ', 2)
    
    if scheme&.casecmp?('Bearer') && token.present?
      @current_user = User.find_by(is_guest: true, guest_token: token)
    end

    unless @current_user
      render json: { error: 'Unauthorized' }, status: :unauthorized
    end
  end

  def current_user
    @current_user
  end
end
