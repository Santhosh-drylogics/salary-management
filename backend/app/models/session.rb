# Server-side login session. The browser holds only a random token in an
# httpOnly cookie; we store its SHA-256 digest, so a database leak does not
# leak usable sessions. Deleting the row revokes the session immediately.
class Session < ApplicationRecord
  TTL = 12.hours
  IDLE_TIMEOUT = 2.hours

  belongs_to :user

  scope :live, -> { where("expires_at > ?", Time.current).where("last_seen_at > ?", IDLE_TIMEOUT.ago) }

  def self.digest(token) = Digest::SHA256.hexdigest(token.to_s)

  # Returns [session, raw_token]. The raw token is only ever sent to the browser.
  def self.start!(user, ip_address: nil, user_agent: nil)
    token = SecureRandom.urlsafe_base64(32)
    session = create!(user:, token_digest: digest(token), ip_address:, user_agent: user_agent.to_s[0, 255],
                      last_seen_at: Time.current, expires_at: TTL.from_now)
    [ session, token ]
  end

  def self.find_live(token)
    return nil if token.blank?

    live.includes(:user).find_by(token_digest: digest(token))
  end

  def touch_last_seen!
    update_column(:last_seen_at, Time.current) if last_seen_at < 1.minute.ago
  end
end
