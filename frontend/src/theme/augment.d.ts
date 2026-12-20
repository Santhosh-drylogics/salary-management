import '@mui/material/styles'

declare module '@mui/material/styles' {
  interface PaletteColor {
    lighter: string
    darker: string
  }
  interface SimplePaletteColorOptions {
    lighter?: string
    darker?: string
  }
  interface TypeBackground {
    neutral: string
  }
  interface CustomShadows {
    card: string
    dropdown: string
    dialog: string
    z8: string
  }
  interface Theme {
    customShadows: CustomShadows
  }
  interface ThemeOptions {
    customShadows?: CustomShadows
  }
}
