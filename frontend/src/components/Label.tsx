import Box from '@mui/material/Box'
import { alpha, useTheme } from '@mui/material/styles'
import type { ReactNode } from 'react'

export type LabelColor = 'default' | 'primary' | 'secondary' | 'info' | 'success' | 'warning' | 'error'

/** Small soft-tinted status label (e.g. Pending, Approved, Denied). */
export function Label({ color = 'default', children }: { color?: LabelColor; children: ReactNode }) {
  const theme = useTheme()
  const tone = color === 'default'
    ? { bg: alpha(theme.palette.grey[500], 0.16), fg: theme.palette.text.secondary }
    : { bg: alpha(theme.palette[color].main, 0.16), fg: theme.palette[color].dark }
  return (
    <Box
      component="span"
      sx={{
        display: 'inline-flex', alignItems: 'center', height: 24, minWidth: 24, px: 0.75,
        borderRadius: 0.75, typography: 'caption', fontWeight: 700, whiteSpace: 'nowrap',
        bgcolor: tone.bg, color: tone.fg,
      }}
    >
      {typeof children === 'string' ? children.charAt(0).toUpperCase() + children.slice(1) : children}
    </Box>
  )
}
