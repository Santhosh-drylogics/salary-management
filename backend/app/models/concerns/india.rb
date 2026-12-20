# Indian reference data used for validation.
module India
  # State / union territory codes (used for Professional Tax by work location).
  STATES = {
    "AN" => "Andaman and Nicobar Islands", "AP" => "Andhra Pradesh", "AR" => "Arunachal Pradesh", "AS" => "Assam",
    "BR" => "Bihar", "CH" => "Chandigarh", "CT" => "Chhattisgarh", "DN" => "Dadra and Nagar Haveli and Daman and Diu",
    "DL" => "Delhi", "GA" => "Goa", "GJ" => "Gujarat", "HR" => "Haryana", "HP" => "Himachal Pradesh",
    "JK" => "Jammu and Kashmir", "JH" => "Jharkhand", "KA" => "Karnataka", "KL" => "Kerala", "LA" => "Ladakh",
    "LD" => "Lakshadweep", "MP" => "Madhya Pradesh", "MH" => "Maharashtra", "MN" => "Manipur", "ML" => "Meghalaya",
    "MZ" => "Mizoram", "NL" => "Nagaland", "OR" => "Odisha", "PY" => "Puducherry", "PB" => "Punjab",
    "RJ" => "Rajasthan", "SK" => "Sikkim", "TN" => "Tamil Nadu", "TG" => "Telangana", "TR" => "Tripura",
    "UP" => "Uttar Pradesh", "UT" => "Uttarakhand", "WB" => "West Bengal"
  }.freeze

  PAN_FORMAT = /\A[A-Z]{5}[0-9]{4}[A-Z]\z/
  IFSC_FORMAT = /\A[A-Z]{4}0[A-Z0-9]{6}\z/
  UAN_FORMAT = /\A\d{12}\z/
  ESI_FORMAT = /\A\d{10}(\d{7})?\z/

  # "2026-27" for any date between 1 April 2026 and 31 March 2027.
  def self.financial_year(date)
    start = date.month >= 4 ? date.year : date.year - 1
    format("%d-%02d", start, (start + 1) % 100)
  end

  def self.fy_start(financial_year) = Date.new(financial_year.to_i, 4, 1)
  def self.fy_end(financial_year) = Date.new(financial_year.to_i + 1, 3, 31)

  def self.mask(value, visible_start: 5, visible_end: 1)
    return nil if value.blank?
    return "*" * value.length if value.length <= visible_start + visible_end

    value[0, visible_start] + ("*" * (value.length - visible_start - visible_end)) + value[-visible_end..]
  end
end
