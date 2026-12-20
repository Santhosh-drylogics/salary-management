# The old unique index never fired: every scope leaves either department_id or
# country_code NULL, and PostgreSQL treats NULLs as distinct by default.
class MakeAccessScopesUnique < ActiveRecord::Migration[8.1]
  COLUMNS = %i[user_id scope_type department_id country_code].freeze
  NAME = :index_access_scopes_uniqueness

  def up
    execute <<~SQL.squish
      DELETE FROM access_scopes a USING access_scopes b
      WHERE a.id > b.id AND a.user_id = b.user_id AND a.scope_type = b.scope_type
        AND a.department_id IS NOT DISTINCT FROM b.department_id
        AND a.country_code IS NOT DISTINCT FROM b.country_code
    SQL
    remove_index :access_scopes, name: NAME
    add_index :access_scopes, COLUMNS, unique: true, nulls_not_distinct: true, name: NAME
  end

  def down
    remove_index :access_scopes, name: NAME
    add_index :access_scopes, COLUMNS, unique: true, name: NAME
  end
end
