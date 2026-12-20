import { createContext, useContext } from 'react'
import type { CurrentUser, Permission } from '../types'

export interface AuthState {
  user: CurrentUser | null
  loading: boolean
  /** True after the server ended the session (expired or revoked) while the app was open. */
  sessionExpired: boolean
  login: (email: string, password: string) => Promise<void>
  /** Signs out this browser, or every session of the user. */
  logout: (everywhere?: boolean) => Promise<void>
  expire: () => void
  refresh: () => Promise<void>
  can: (permission: Permission) => boolean
  canAny: (permissions: Permission[]) => boolean
}

export const AuthContext = createContext<AuthState | null>(null)

export function useAuth(): AuthState {
  const ctx = useContext(AuthContext)
  if (!ctx) throw new Error('useAuth must be used inside <AuthProvider>')
  return ctx
}

/** Builds the permission helpers from a user. Exported for tests. */
export function permissionHelpers(user: CurrentUser | null) {
  const set = new Set(user?.permissions ?? [])
  const can = (p: Permission) => set.has(p)
  return { can, canAny: (ps: Permission[]) => ps.some(can) }
}
