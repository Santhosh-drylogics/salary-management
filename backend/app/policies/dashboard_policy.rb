# frozen_string_literal: true

class DashboardPolicy < ApplicationPolicy
  def show? = can?("employees.read")
  def payroll? = can?("salaries.read")
end
