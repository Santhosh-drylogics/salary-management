# A small organization with two departments × two countries, shared by the
# access-control specs:
#   eng_in, eng_us, fin_in, fin_us
RSpec.shared_context "org fixture" do
  let!(:eng) { create(:department, name: "Engineering", code: "ENG") }
  let!(:fin) { create(:department, name: "Finance", code: "FIN") }
  let!(:eng_in) { create(:employee, department: eng, country_code: "IN", first_name: "Eng", last_name: "India") }
  let!(:eng_us) { create(:employee, department: eng, country_code: "US", first_name: "Eng", last_name: "States") }
  let!(:fin_in) { create(:employee, department: fin, country_code: "IN", first_name: "Fin", last_name: "India") }
  let!(:fin_us) { create(:employee, department: fin, country_code: "US", first_name: "Fin", last_name: "States") }
  let(:all_employees) { [ eng_in, eng_us, fin_in, fin_us ] }
end
