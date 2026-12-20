import LinearProgress from '@mui/material/LinearProgress'
import { Suspense, lazy, useEffect } from 'react'
import { BrowserRouter, Navigate, Route, Routes, useLocation, useNavigate } from 'react-router-dom'
import { setApiHandlers } from './api/client'
import { AuthProvider } from './auth/AuthProvider'
import { Label } from './components/Label'
import { AppThemeProvider } from './theme/AppThemeProvider'
import { RequirePermission } from './auth/RequirePermission'
import { useAuth } from './auth/AuthContext'
import { Layout } from './components/Layout'
import { requiredFor, visibleNavItems } from './navigation/navConfig'
import { AccessDeniedPage } from './pages/AccessDeniedPage'
import { LoginPage } from './pages/LoginPage'

// Pages are code-split; login and 403 stay in the main bundle.
const AuditLogsPage = lazy(() => import('./pages/AuditLogsPage').then((m) => ({ default: m.AuditLogsPage })))
const DashboardPage = lazy(() => import('./pages/DashboardPage').then((m) => ({ default: m.DashboardPage })))
const EmployeeDetailPage = lazy(() => import('./pages/EmployeeDetailPage').then((m) => ({ default: m.EmployeeDetailPage })))
const EmployeesPage = lazy(() => import('./pages/EmployeesPage').then((m) => ({ default: m.EmployeesPage })))
const NotFoundPage = lazy(() => import('./pages/NotFoundPage').then((m) => ({ default: m.NotFoundPage })))
const ReferenceDataPage = lazy(() => import('./pages/ReferenceDataPage').then((m) => ({ default: m.ReferenceDataPage })))
const RolesPage = lazy(() => import('./pages/RolesPage').then((m) => ({ default: m.RolesPage })))
const UsersPage = lazy(() => import('./pages/UsersPage').then((m) => ({ default: m.UsersPage })))
const ExportsPage = lazy(() => import('./pages/ExportsPage').then((m) => ({ default: m.ExportsPage })))
const ImportPage = lazy(() => import('./pages/ImportPage').then((m) => ({ default: m.ImportPage })))
const PayrollRunsPage = lazy(() => import('./pages/payroll/PayrollRunsPage').then((m) => ({ default: m.PayrollRunsPage })))
const PayrollRunDetailPage = lazy(() => import('./pages/payroll/PayrollRunDetailPage').then((m) => ({ default: m.PayrollRunDetailPage })))
const SalaryComponentsPage = lazy(() => import('./pages/settings/SalaryComponentsPage').then((m) => ({ default: m.SalaryComponentsPage })))
const SalaryStructuresPage = lazy(() => import('./pages/settings/SalaryStructuresPage').then((m) => ({ default: m.SalaryStructuresPage })))
const SalaryStructureEditorPage = lazy(() => import('./pages/settings/SalaryStructureEditorPage').then((m) => ({ default: m.SalaryStructureEditorPage })))
const StatutorySettingsPage = lazy(() => import('./pages/settings/StatutorySettingsPage').then((m) => ({ default: m.StatutorySettingsPage })))
const StatutoryRuleSetPage = lazy(() => import('./pages/settings/StatutoryRuleSetPage').then((m) => ({ default: m.StatutoryRuleSetPage })))

/** Routes API 401/403 responses to the login and Access Denied pages. */
function ApiNavigationBridge() {
  const navigate = useNavigate()
  const location = useLocation()
  const { expire } = useAuth()
  useEffect(() => {
    setApiHandlers({
      onUnauthorized: () => {
        expire()
        navigate('/login', { replace: true, state: { from: location.pathname } })
      },
      onForbidden: () => navigate('/403', { state: { from: location.pathname } }),
    })
  }, [navigate, location.pathname, expire])
  return null
}

/** Dashboard if permitted, otherwise the first page the user may open. */
function Home() {
  const { can, canAny } = useAuth()
  if (can('employees.read')) return <DashboardPage />
  const first = visibleNavItems(canAny)[0]
  return <Navigate to={first ? first.path : '/403'} replace state={{ from: '/', required: ['employees.read'] }} />
}

const guard = (path: string, element: React.ReactNode) => (
  <RequirePermission anyOf={requiredFor(path)}>{element}</RequirePermission>
)

export function AppRoutes() {
  return (
    <Suspense fallback={<LinearProgress aria-label="Loading" sx={{ position: 'fixed', top: 0, left: 0, right: 0 }} />}>
      <Routes>
        <Route path="/login" element={<LoginPage />} />
        <Route path="/403" element={<AccessDeniedPage />} />
        <Route element={<RequirePermission><Layout /></RequirePermission>}>
          <Route index element={<Home />} />
          <Route path="employees" element={guard('/employees', <EmployeesPage />)} />
          <Route path="employees/:id" element={guard('/employees', <EmployeeDetailPage />)} />
          <Route
            path="departments"
            element={guard('/departments', (
              <ReferenceDataPage
                title="Departments" subtitle="Organizational units employees belong to." endpoint="/departments" paramKey="department"
                fields={[{ name: 'name', label: 'Name', required: true }, { name: 'code', label: 'Code', required: true }]}
                columns={[{ label: 'Code', render: (r) => <code>{String(r.code)}</code> }, { label: 'Name', render: (r) => String(r.name) }]}
              />
            ))}
          />
          <Route
            path="designations"
            element={guard('/designations', (
              <ReferenceDataPage
                title="Designations" subtitle="Job titles within a department. Independent of system roles." endpoint="/designations" paramKey="designation"
                fields={[
                  { name: 'name', label: 'Name', required: true },
                  { name: 'department_id', label: 'Department ID', type: 'number', required: true },
                  { name: 'level', label: 'Level', type: 'number', required: true },
                  { name: 'description', label: 'Description' },
                  { name: 'active', label: 'Active', type: 'checkbox' },
                ]}
                columns={[
                  { label: 'Name', render: (r) => String(r.name) },
                  { label: 'Department', render: (r) => String(r.department_id) },
                  { label: 'Level', render: (r) => String(r.level) },
                  { label: 'Active', render: (r) => <Label color={r.active ? 'success' : 'default'}>{r.active ? 'Active' : 'Inactive'}</Label> },
                ]}
              />
            ))}
          />
          <Route path="payroll" element={guard('/payroll', <PayrollRunsPage />)} />
          <Route path="payroll/:id" element={guard('/payroll', <PayrollRunDetailPage />)} />
          <Route path="exports" element={guard('/exports', <ExportsPage />)} />
          <Route path="salary-components" element={guard('/salary-components', <SalaryComponentsPage />)} />
          <Route path="salary-structures" element={guard('/salary-structures', <SalaryStructuresPage />)} />
          <Route path="salary-structures/new" element={guard('/salary-structures', <SalaryStructureEditorPage />)} />
          <Route path="salary-structures/:id" element={guard('/salary-structures', <SalaryStructureEditorPage />)} />
          <Route path="statutory" element={guard('/statutory', <StatutorySettingsPage />)} />
          <Route path="statutory/:id" element={guard('/statutory', <StatutoryRuleSetPage />)} />
          <Route path="import" element={guard('/import', <ImportPage />)} />
          <Route path="users" element={guard('/users', <UsersPage />)} />
          <Route path="roles" element={guard('/roles', <RolesPage />)} />
          <Route path="audit-logs" element={guard('/audit-logs', <AuditLogsPage />)} />
          <Route path="*" element={<NotFoundPage />} />
        </Route>
      </Routes>
    </Suspense>
  )
}

export default function App() {
  return (
    <AppThemeProvider>
      <BrowserRouter>
        <AuthProvider>
          <ApiNavigationBridge />
          <AppRoutes />
        </AuthProvider>
      </BrowserRouter>
    </AppThemeProvider>
  )
}
