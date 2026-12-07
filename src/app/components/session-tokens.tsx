'use client'

import { useState } from 'react'
import { createClient } from '@/src/lib/supabase/client'

type SessionTokens = {
  accessToken: string
  refreshToken: string
}

export default function SessionTokens() {
  const [tokens, setTokens] = useState<SessionTokens | null>(null)
  const [error, setError] = useState('')

  // Keep refresh-token display out of production builds.
  if (process.env.NODE_ENV !== 'development') return null

  async function showTokens() {
    setError('')
    const { data, error: sessionError } = await createClient().auth.getSession()
    if (sessionError || !data.session) {
      setTokens(null)
      setError(sessionError?.message ?? 'No signed-in session was found.')
      return
    }

    const nextTokens = {
      accessToken: data.session.access_token,
      refreshToken: data.session.refresh_token,
    }
    console.log('Access Token:', nextTokens.accessToken)
    console.log('Refresh Token:', nextTokens.refreshToken)
    setTokens(nextTokens)
  }

  return (
    <section className="mt-6 max-w-3xl rounded-2xl border border-amber-200 bg-amber-50 p-5 sm:p-7">
      <h2 className="text-lg font-semibold text-[#18332c]">Session tokens · development only</h2>
      <p className="mt-1 text-sm text-[#718078]">Use the access token as the Postman Bearer token. Keep both tokens private.</p>
      <div className="mt-4 flex flex-wrap gap-3">
        <button type="button" onClick={showTokens} className="rounded-xl bg-[#1d493d] px-4 py-2.5 text-sm font-semibold text-white hover:bg-[#28604f]">
          Show current tokens
        </button>
        {tokens && <button type="button" onClick={() => setTokens(null)} className="rounded-xl border border-[#dce5de] bg-white px-4 py-2.5 text-sm font-semibold text-[#486255] hover:bg-[#f7f9f7]">Hide tokens</button>}
      </div>
      {error && <p role="alert" className="mt-4 text-sm text-red-700">{error}</p>}
      {tokens && (
        <dl className="mt-5 space-y-4">
          <div>
            <dt className="mb-1 text-sm font-semibold text-[#355347]">Access token</dt>
            <dd><textarea readOnly value={tokens.accessToken} rows={4} className="w-full break-all rounded-xl border border-amber-200 bg-white p-3 font-mono text-xs text-[#18332c]" /></dd>
          </div>
          <div>
            <dt className="mb-1 text-sm font-semibold text-[#355347]">Refresh token</dt>
            <dd><textarea readOnly value={tokens.refreshToken} rows={2} className="w-full break-all rounded-xl border border-amber-200 bg-white p-3 font-mono text-xs text-[#18332c]" /></dd>
          </div>
        </dl>
      )}
    </section>
  )
}
