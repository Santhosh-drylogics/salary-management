# frozen_string_literal: true

class SalaryStructureSerializer
  def initialize(structure) = @structure = structure

  def as_json(*)
    s = @structure
    {
      id: s.id, name: s.name, country_code: s.country_code, version: s.version, lineage_id: s.lineage_id, active: s.active,
      description: s.description, ctc_includes_employer_contributions: s.ctc_includes_employer_contributions,
      in_use: s.compensations.exists?,
      components: s.structure_components.map do |sc|
        { id: sc.id, salary_component_id: sc.salary_component_id, code: sc.salary_component.code, name: sc.salary_component.name,
          calc_type: sc.calc_type, value: sc.value.to_s, base_component_id: sc.base_component_id,
          base_code: sc.base_component&.code, position: sc.position }
      end
    }
  end
end
