# frozen_string_literal: true

# Default-deny base policy. Every action is forbidden and every scope is
# empty unless a subclass explicitly grants it.
class ApplicationPolicy
  attr_reader :user, :record

  def initialize(user, record)
    raise Pundit::NotAuthorizedError, "must be signed in" unless user

    @user = user
    @record = record
  end

  def index? = false
  def show? = false
  def new? = false
  def create? = false
  def update? = false
  def destroy? = false

  private

  def can?(key) = user.permission?(key)

  def scopes = user.access_scope_resolver

  class Scope
    def initialize(user, scope)
      raise Pundit::NotAuthorizedError, "must be signed in" unless user

      @user = user
      @scope = scope
    end

    def resolve = scope.none

    private

    attr_reader :user, :scope
  end
end
