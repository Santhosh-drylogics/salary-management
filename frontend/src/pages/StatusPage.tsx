import Box from '@mui/material/Box'
import Button from '@mui/material/Button'
import Typography from '@mui/material/Typography'
import type { ReactNode } from 'react'
import { Link } from 'react-router-dom'

/** Full-height centered layout shared by the 403 and 404 pages. */
export function StatusPage({ code, title, children }: { code: string; title: string; children: ReactNode }) {
  return (
    <Box component="main" sx={{ minHeight: '80vh', display: 'grid', placeItems: 'center', p: 3 }}>
      <Box sx={{ maxWidth: 480, textAlign: 'center' }}>
        <Typography
          aria-hidden="true"
          sx={(t) => ({
            fontSize: { xs: 96, md: 128 }, fontWeight: 800, lineHeight: 1,
            background: `linear-gradient(135deg, ${t.palette.primary.light}, ${t.palette.primary.darker})`,
            WebkitBackgroundClip: 'text', backgroundClip: 'text', color: 'transparent',
          })}
        >
          {code}
        </Typography>
        <Typography variant="h3" component="h1" sx={{ mt: 2 }}>{title}</Typography>
        <Box sx={{ color: 'text.secondary', mt: 2, mb: 5 }}>{children}</Box>
        <Button component={Link} to="/" size="large" variant="contained" color="inherit">Back to dashboard</Button>
      </Box>
    </Box>
  )
}
