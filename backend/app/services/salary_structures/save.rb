# frozen_string_literal: true

module SalaryStructures
  # Creates a structure, or edits one. Editing a structure that
  # compensations already use creates version N+1 (and deactivates the old
  # one) so existing breakdowns and payroll entries stay explainable.
  class Save < ApplicationService
    def initialize(actor:, attributes:, structure: nil)
      @actor = actor
      @structure = structure
      @attributes = attributes.to_h.deep_symbolize_keys
    end

    def call
      authorize!(@actor, @structure || SalaryStructure, @structure ? :update? : :create?, action: "salary_structure.save")
      rules = Array(@attributes.delete(:components))

      SalaryStructure.transaction do
        if @structure&.in_use?
          previous = @structure
          @structure = SalaryStructure.new(previous.slice(:name, :country_code, :description,
                                                          :ctc_includes_employer_contributions)
            .merge(lineage_id: previous.lineage_id, version: next_version(previous)))
          previous.update!(active: false)
          action = "salary_structure.new_version"
        else
          action = @structure ? "salary_structure.update" : "salary_structure.create"
          @structure ||= SalaryStructure.new
          @structure.structure_components.each(&:mark_for_destruction)
        end
        @structure.assign_attributes(@attributes.slice(:name, :country_code, :description, :active,
                                                       :ctc_includes_employer_contributions))
        rules.each_with_index do |rule, i|
          @structure.structure_components.build(
            salary_component_id: rule[:salary_component_id], calc_type: rule[:calc_type], value: rule[:value] || 0,
            base_component_id: rule[:base_component_id].presence, position: i
          )
        end
        @structure.save!
        AuditLogger.log(action:, actor: @actor, resource: @structure,
                        metadata: { version: @structure.version, lineage_id: @structure.lineage_id,
                                    components: rules.map { |r| r.slice(:salary_component_id, :calc_type, :value, :base_component_id) } })
      end
      @structure
    end

    private

    def next_version(previous)
      SalaryStructure.where(lineage_id: previous.lineage_id).maximum(:version).to_i + 1
    end
  end
end
