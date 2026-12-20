# Strings that look like formulas (=, +, -, @) are written as text, never

Mime::Type.register "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", :xlsx unless Mime[:xlsx]
# evaluated by Excel (spreadsheet formula injection).
Axlsx.escape_formulas = true
Prawn::Fonts::AFM.hide_m17n_warning = true
