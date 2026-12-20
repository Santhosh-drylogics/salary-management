# frozen_string_literal: true

module Api
  module V1
    # Page-number pagination for index actions: `?page=` (from 1) and
    # `?per_page=` (1..MAX_PER_PAGE). Returns the page of the relation and the
    # `meta` the frontend tables read.
    module Pagination
      MAX_PER_PAGE = 100

      private

      def paginate(relation, default_per_page: 25)
        page = [ params.fetch(:page, 1).to_i, 1 ].max
        per_page = params.fetch(:per_page, default_per_page).to_i.clamp(1, MAX_PER_PAGE)
        total = relation.count
        [ relation.offset((page - 1) * per_page).limit(per_page), { page:, per_page:, total: } ]
      end
    end
  end
end
