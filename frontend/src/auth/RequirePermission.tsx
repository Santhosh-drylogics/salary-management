import LinearProgress from '@mui/material/LinearProgress'
import type { ReactNode } from 'react'
import { Navigate, useLocation } from 'react-router-dom'
import type { Permission } from '../types'
import { useAuth } from './AuthContext'

interface Props {
  /** User needs at least one of these. Omit to require only sign-in. */
  anyOf?: Permission[]
  children: ReactNode
}

/**
 * Route guard. This is a UX convenience only: the API rejects the same
 * requests with 401/403/404 regardless of what the frontend renders.
 */
export function RequirePermission({ anyOf, children }: Props) {
  const { user, loading, canAny } = useAuth()
  const location = useLocation()

  if (loading) return <LinearProgress aria-label="Loading" sx={{ position: 'fixed', top: 0, left: 0, right: 0 }} />
  if (!user) return <Navigate to="/login" replace state={{ from: location.pathname }} />
  if (anyOf && !canAny(anyOf)) {
    return <Navigate to="/403" replace state={{ from: location.pathname, required: anyOf }} />
  }
  return <>{children}</>
}
