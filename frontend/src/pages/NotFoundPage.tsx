import Typography from '@mui/material/Typography'
import { StatusPage } from './StatusPage'

export function NotFoundPage() {
  return (
    <StatusPage code="404" title="Not found">
      <Typography>This page or record doesn’t exist, or is outside your access scope.</Typography>
    </StatusPage>
  )
}
