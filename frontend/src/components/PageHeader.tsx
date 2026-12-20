import Stack from '@mui/material/Stack'
import Typography from '@mui/material/Typography'
import type { ReactNode } from 'react'

export function PageHeader({ title, subtitle, action }: { title: string; subtitle?: ReactNode; action?: ReactNode }) {
  return (
    <Stack direction={{ xs: 'column', sm: 'row' }} spacing={2} sx={{ mb: { xs: 3, md: 5 }, alignItems: { sm: 'center' }, justifyContent: 'space-between' }}>
      <div>
        <Typography variant="h4">{title}</Typography>
        {subtitle && <Typography variant="body2" sx={{ color: 'text.secondary', mt: 0.5 }}>{subtitle}</Typography>}
      </div>
      {action && <Stack direction="row" spacing={1.5}>{action}</Stack>}
    </Stack>
  )
}
