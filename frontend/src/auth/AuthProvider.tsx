import { useCallback, useEffect, useMemo, useState, type ReactNode } from 'react'
import { api } from '../api/client'
import type { CurrentUser } from '../types'
import { AuthContext, permissionHelpers, type AuthState } from './AuthContext'

/**
 * Loads roles and permissions from the authenticated current-user API
 * (GET /api/v1/me). The session lives in an httpOnly cookie, so the app
 * learns whether it is signed in by asking the server. The server is the
 * source of truth and enforces every permission again.
 */
export function AuthProvider({ children }: { children: ReactNode }) {
  const [user, setUser] = useState<CurrentUser | null>(null)
  const [loading, setLoading] = useState(true)
  const [sessionExpired, setSessionExpired] = useState(false)

  const refresh = useCallback(async () => {
    try {
      setUser(await api.get<CurrentUser>('/me'))
    } catch {
      setUser(null)
    }
  }, [])

  // Check for an existing session once on startup.
  useEffect(() => {
    let cancelled = false
    api.get<CurrentUser>('/me').then(
      (me) => {
        if (cancelled) return
        setUser(me)
        setLoading(false)
      },
      () => {
        if (cancelled) return
        setLoading(false)
      },
    )
    return () => {
      cancelled = true
    }
  }, [])

  const login = useCallback(async (email: string, password: string) => {
    const { user: me } = await api.post<{ user: CurrentUser }>('/session', { email, password })
    setSessionExpired(false)
    setUser(me)
  }, [])

  const logout = useCallback(async (everywhere = false) => {
    try {
      await api.delete(everywhere ? '/session/all' : '/session')
    } catch {
      // Already signed out on the server; clear the local state anyway.
    }
    setUser(null)
  }, [])

  /** Called when the API answers 401 mid-session. */
  const expire = useCallback(() => {
    setUser((current) => {
      if (current) setSessionExpired(true)
      return null
    })
  }, [])

  const value = useMemo<AuthState>(
    () => ({ user, loading, sessionExpired, login, logout, expire, refresh, ...permissionHelpers(user) }),
    [user, loading, sessionExpired, login, logout, expire, refresh],
  )

  return <AuthContext.Provider value={value}>{children}</AuthContext.Provider>
}
