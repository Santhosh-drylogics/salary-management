# frozen_string_literal: true

module Api
  module V1
    class DesignationsController < BaseController
      include ReferenceCrud
      reference_data Designation, permit: %i[name department_id level description active]
    end
  end
end
