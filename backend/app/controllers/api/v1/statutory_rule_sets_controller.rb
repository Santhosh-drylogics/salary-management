# frozen_string_literal: true

module Api
  module V1
    class StatutoryRuleSetsController < BaseController
      def index
        records = policy_scope(StatutoryRuleSet).includes(:created_by, :activated_by).order(financial_year: :desc, version: :desc)
        authorize StatutoryRuleSet
        render json: { data: records.map { |r| serialize(r, params: false) } }
      end

      def show
        record = find
        authorize record
        render json: serialize(record)
      end

      # The JSON schema, so the editor can describe fields.
      def schema
        authorize StatutoryRuleSet, :index?
        render json: JSON.parse(File.read(StatutoryRuleSet::SCHEMA_PATH))
      end

      # New draft for a financial year; `copy_from_id` starts from an existing version.
      def create
        authorize StatutoryRuleSet
        attrs = permitted.to_h
        if params[:copy_from_id].present?
          source = policy_scope(StatutoryRuleSet).find(params[:copy_from_id])
          attrs["params"] ||= source.params
          attrs["financial_year"] ||= source.financial_year
        end
        record = StatutoryRuleSets::Save.call(actor: current_user, attributes: attrs)
        render json: serialize(record), status: :created
      end

      def update
        record = find
        authorize record
        StatutoryRuleSets::Save.call(actor: current_user, rule_set: record, attributes: permitted)
        render json: serialize(record)
      end

      def destroy
        record = find
        authorize record
        unless record.destroy
          return render json: { error: "Cannot delete", details: record.errors.to_hash }, status: :unprocessable_content
        end
        AuditLogger.log(action: "statutory_rule_set.destroy", resource: record, metadata: { version: record.version })
        head :no_content
      end

      def activate
        record = find
        authorize record
        StatutoryRuleSets::Activate.call(actor: current_user, rule_set: record)
        render json: serialize(record)
      end

      private

      def find = policy_scope(StatutoryRuleSet).find(params[:id])

      def permitted
        p = params.require(:statutory_rule_set)
        out = p.permit(:financial_year, :notes)
        out[:params] = p[:params].to_unsafe_h if p[:params].present?
        out
      end

      def serialize(r, params: true)
        active = StatutoryRuleSet.active.find_by(country_code: r.country_code, financial_year: r.financial_year)
        json = {
          id: r.id, country_code: r.country_code, financial_year: r.financial_year, version: r.version, status: r.status,
          notes: r.notes, unverified: r.unverified?, activated_at: r.activated_at, created_at: r.created_at,
          created_by: r.created_by&.slice(:id, :name), activated_by: r.activated_by&.slice(:id, :name),
          in_use: r.payroll_runs.exists?
        }
        if params
          json[:params] = r.params
          json[:diff_from_active] = active && active.id != r.id ? StatutoryRuleSets.diff(active.params, r.params) : []
        end
        json
      end
    end
  end
end
