/**
 * Design tokens for the Minimals-style look (measured from the public demo
 * at minimals.cc and re-implemented here; no template code is used).
 */
export const grey = {
  50: '#FCFDFD',
  100: '#F9FAFB',
  200: '#F4F6F8',
  300: '#DFE3E8',
  400: '#C4CDD5',
  500: '#919EAB',
  600: '#637381',
  700: '#454F5B',
  800: '#1C252E',
  900: '#141A21',
} as const

const color = (lighter: string, light: string, main: string, dark: string, darker: string) => ({
  lighter, light, main, dark, darker, contrastText: '#FFFFFF',
})

export const palette = {
  primary: color('#C8FAD6', '#5BE49B', '#00A76F', '#007867', '#004B50'),
  secondary: color('#EFD6FF', '#C684FF', '#8E33FF', '#5119B7', '#27097A'),
  info: color('#CAFDF5', '#61F3F3', '#00B8D9', '#006C9C', '#003768'),
  success: color('#D3FCD2', '#77ED8B', '#22C55E', '#118D57', '#065E49'),
  warning: { ...color('#FFF5CC', '#FFD666', '#FFAB00', '#B76E00', '#7A4100'), contrastText: grey[800] },
  error: color('#FFE9D5', '#FFAC82', '#FF5630', '#B71D18', '#7A0916'),
}

/** rgba() helper for the grey channel used by shadows and borders. */
export const greyChannel = (opacity: number) => `rgba(145, 158, 171, ${opacity})`

export const fontFamily = '"Public Sans Variable", -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif'
