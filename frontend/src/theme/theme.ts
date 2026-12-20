import { alpha, createTheme, type Theme } from '@mui/material/styles'
import { fontFamily, grey, greyChannel, palette } from './tokens'

const customShadows = {
  card: `0 0 2px 0 ${greyChannel(0.2)}, 0 12px 24px -4px ${greyChannel(0.12)}`,
  dropdown: `0 0 2px 0 ${greyChannel(0.24)}, -20px 20px 40px -4px ${greyChannel(0.24)}`,
  dialog: `-40px 40px 80px -8px ${alpha('#000000', 0.24)}`,
  z8: `0 8px 16px 0 ${greyChannel(0.16)}`,
}

export const theme: Theme = createTheme({
  palette: {
    mode: 'light',
    ...palette,
    grey,
    text: { primary: grey[800], secondary: grey[600], disabled: grey[500] },
    background: { default: '#FFFFFF', paper: '#FFFFFF', neutral: grey[200] },
    divider: greyChannel(0.2),
    action: {
      hover: greyChannel(0.08),
      selected: greyChannel(0.16),
      disabled: greyChannel(0.8),
      disabledBackground: greyChannel(0.24),
      focus: greyChannel(0.24),
    },
  },
  shape: { borderRadius: 8 },
  customShadows,
  typography: {
    fontFamily,
    h1: { fontWeight: 800, fontSize: '2.5rem', lineHeight: 1.25 },
    h2: { fontWeight: 800, fontSize: '2rem', lineHeight: 1.33 },
    h3: { fontWeight: 700, fontSize: '1.5rem', lineHeight: 1.5 },
    h4: { fontWeight: 700, fontSize: '1.5rem', lineHeight: 1.5 },
    h5: { fontWeight: 700, fontSize: '1.125rem', lineHeight: 1.5 },
    h6: { fontWeight: 600, fontSize: '1.0625rem', lineHeight: 1.55 },
    subtitle1: { fontWeight: 600, fontSize: '1rem', lineHeight: 1.5 },
    subtitle2: { fontWeight: 600, fontSize: '0.875rem', lineHeight: 1.57 },
    body1: { fontSize: '1rem', lineHeight: 1.5 },
    body2: { fontSize: '0.875rem', lineHeight: 1.57 },
    caption: { fontSize: '0.75rem', lineHeight: 1.5 },
    overline: { fontWeight: 700, fontSize: '0.6875rem', lineHeight: 1.5, letterSpacing: '0.05em' },
    button: { fontWeight: 700, fontSize: '0.875rem', textTransform: 'none' },
  },
  components: {
    MuiCssBaseline: {
      styleOverrides: {
        body: { WebkitFontSmoothing: 'antialiased' },
        code: { fontFamily: '"JetBrains Mono", ui-monospace, SFMono-Regular, Menlo, monospace', fontSize: '0.8125rem' },
      },
    },
    MuiPaper: { defaultProps: { elevation: 0 }, styleOverrides: { root: { backgroundImage: 'none' } } },
    MuiCard: {
      styleOverrides: {
        root: ({ theme }) => ({
          position: 'relative',
          borderRadius: 16,
          boxShadow: theme.customShadows.card,
        }),
      },
    },
    MuiCardHeader: {
      defaultProps: { slotProps: { title: { variant: 'h6' }, subheader: { variant: 'body2' } } },
      styleOverrides: { root: ({ theme }) => ({ padding: theme.spacing(3, 3, 0) }) },
    },
    MuiCardContent: { styleOverrides: { root: ({ theme }) => ({ padding: theme.spacing(3) }) } },
    MuiButton: {
      defaultProps: { disableElevation: true },
      styleOverrides: {
        root: { borderRadius: 8 },
        sizeMedium: { height: 36 },
        sizeLarge: { height: 48, fontSize: '0.9375rem' },
      },
      // Minimals-style dark "inherit" buttons: the primary call to action in forms and page headers.
      variants: [
        {
          props: { variant: 'contained', color: 'inherit' },
          style: { color: '#FFFFFF', backgroundColor: grey[800], '&:hover': { backgroundColor: grey[700] } },
        },
        {
          props: { variant: 'outlined', color: 'inherit' },
          style: { borderColor: greyChannel(0.32), '&:hover': { borderColor: grey[800], backgroundColor: greyChannel(0.08) } },
        },
      ],
    },
    MuiOutlinedInput: {
      styleOverrides: {
        root: ({ theme }) => ({
          borderRadius: 8,
          '& .MuiOutlinedInput-notchedOutline': { borderColor: greyChannel(0.2) },
          '&:hover .MuiOutlinedInput-notchedOutline': { borderColor: theme.palette.text.primary },
          '&.Mui-focused .MuiOutlinedInput-notchedOutline': { borderColor: theme.palette.text.primary, borderWidth: 2 },
        }),
      },
    },
    MuiInputLabel: { styleOverrides: { root: { '&.Mui-focused': { color: grey[800] } } } },
    MuiTableCell: {
      styleOverrides: {
        root: { borderBottomStyle: 'dashed', borderBottomColor: greyChannel(0.2) },
        head: ({ theme }) => ({
          fontSize: '0.875rem',
          fontWeight: 600,
          color: theme.palette.text.secondary,
          backgroundColor: theme.palette.background.neutral,
          borderBottom: 'none',
        }),
      },
    },
    MuiTableRow: { styleOverrides: { root: { '&:last-of-type td': { borderBottom: 'none' } } } },
    MuiTooltip: { styleOverrides: { tooltip: { backgroundColor: grey[800] } } },
    MuiDialog: {
      styleOverrides: {
        paper: ({ theme }) => ({ borderRadius: 16, boxShadow: theme.customShadows.dialog }),
      },
    },
    MuiMenu: { styleOverrides: { paper: ({ theme }) => ({ boxShadow: theme.customShadows.dropdown }) } },
    MuiPopover: { styleOverrides: { paper: ({ theme }) => ({ boxShadow: theme.customShadows.dropdown, borderRadius: 10 }) } },
    MuiAlert: { styleOverrides: { root: { borderRadius: 8 } } },
    MuiLink: { defaultProps: { underline: 'hover' } },
    MuiChip: { styleOverrides: { root: { borderRadius: 8, fontWeight: 500 } } },
  },
})
