import Typography from '@mui/material/Typography'
import type { ReactNode } from 'react'

/** A labelled read-only value. */
export function Fact({ label, children }: { label: string; children: ReactNode }) {
  return (
    <div>
      <Typography variant="caption" sx={{ color: 'text.secondary' }}>{label}</Typography>
      <Typography variant="body2" component="div">{children}</Typography>
    </div>
  )
}
