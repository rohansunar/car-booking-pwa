import { NextResponse } from 'next/server'
import { createClient } from '@/src/lib/supabase/server'

export async function GET(request: Request) {
  const callbackUrl = new URL(request.url)
  const code = callbackUrl.searchParams.get('code')
  if (code) {
    const supabase = await createClient()
    const { error } = await supabase.auth.exchangeCodeForSession(code)
    if (!error) {
      const { error: provisioningError } = await supabase.rpc('provision_current_user_operator')
      if (!provisioningError) {
        // Existing users are provisioned after the OAuth exchange, so refresh
        // once to get a token containing the newly derived user_role claim.
        const { error: refreshError } = await supabase.auth.refreshSession()
        if (!refreshError) return NextResponse.redirect(new URL('/operator', callbackUrl.origin))
        console.error('Could not refresh session after operator provisioning:', refreshError)
      }
      if (provisioningError) {
        console.error('Could not provision operator membership:', provisioningError)
      }
    }
  }


  const loginUrl = new URL('/login', callbackUrl.origin)
  loginUrl.searchParams.set('error', 'google_auth')
  return NextResponse.redirect(loginUrl)
}
