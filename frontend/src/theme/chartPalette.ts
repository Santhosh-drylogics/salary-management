/**
 * Categorical chart colours, in fixed order (never cycled). Validated with the dataviz
 * palette checker on the white surface: CVD ΔE ≥ 11.8, normal-vision ΔE ≥ 23.8 for adjacent
 * pairs. Three slots sit below 3:1 contrast, so every chart using them also offers a table view.
 */
export const chartSeries = ['#257de0', '#f47230', '#00b894', '#f2a600'] as const
