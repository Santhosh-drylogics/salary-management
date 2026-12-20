# frozen_string_literal: true

module AccessControl
  # Idempotently writes Matrix into the database. Role permission sets are
  # reset to the matrix defaults.
  class Seeder
    def self.call = new.call

    def call
      ActiveRecord::Base.transaction do
        permissions = Matrix::PERMISSIONS.to_h do |key, description|
          permission = Permission.find_or_initialize_by(key: key)
          permission.update!(description: description)
          [ key, permission ]
        end

        Matrix::ROLES.each do |key, attrs|
          role = Role.find_or_initialize_by(key: key)
          role.update!(attrs)
          role.permissions = Matrix::ROLE_PERMISSIONS.fetch(key).map { |k| permissions.fetch(k) }
        end
      end
    end
  end
end
