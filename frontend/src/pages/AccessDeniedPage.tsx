import Typography from '@mui/material/Typography'
import { useLocation } from 'react-router-dom'
import { useAuth } from '../auth/AuthContext'
import { StatusPage } from './StatusPage'

export function AccessDeniedPage() {
  const { user } = useAuth()
  const state = useLocation().state as { from?: string; required?: string[] } | null

  return (
    <StatusPage code="403" title="Access denied">
      <Typography>
        You don’t have permission to view {state?.from ? <code>{state.from}</code> : 'this page'}
        {state?.required?.length ? (
          <> — it requires {state.required.map((p, i) => <span key={p}>{i > 0 && ' or '}<code>{p}</code></span>)}</>
        ) : null}
        .
      </Typography>
      {user && (
        <Typography variant="body2" sx={{ mt: 1.5 }}>
          Signed in as {user.name} ({user.roles.map((r) => r.name).join(', ') || 'no role'}). Ask an administrator if you need access.
        </Typography>
      )}
    </StatusPage>
  )
}
