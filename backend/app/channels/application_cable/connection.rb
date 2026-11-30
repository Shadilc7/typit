module ApplicationCable
  class Connection < ActionCable::Connection::Base
    identified_by :current_user

    def connect
      self.current_user = find_verified_user
    end

    private

    def find_verified_user
      token = request.params[:token]
      if token.present?
        user = User.find_by(is_guest: true, guest_token: token)
        return user if user
      end
      
      reject_unauthorized_connection
    end
  end
end
