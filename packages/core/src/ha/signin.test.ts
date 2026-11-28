import { describe, expect, it } from 'vitest'
import { SignInFlow, clientIdFor, type Post } from './signin'

/** A Home Assistant that answers what the test lists, in order, and remembers what it was asked. */
function home(answers: Array<{ status?: number; body: unknown }>) {
  const asked: Array<{ url: string; body: Record<string, unknown> }> = []
  const post: Post = async (url, body) => {
    asked.push({ url, body: JSON.parse(body) })
    const answer = answers.shift()
    if (!answer) throw new Error('nothing listens here')
    return { status: answer.status ?? 200, body: answer.body }
  }
  return { post, asked }
}

const form = (step_id: string, errors: Record<string, string> | null = null) => ({ body: { type: 'form', flow_id: 'f1', step_id, errors } })

describe('signing in with a name and a password', () => {
  it('names itself after an address of the same Home Assistant', () => {
    expect(clientIdFor('http://home.test:8123/ ')).toBe('http://home.test:8123/local/paddock.html')
  })

  it('goes straight through without a second factor', async () => {
    const ha = home([form('init'), { body: { type: 'create_entry', result: 'the-code' } }])
    const flow = new SignInFlow('http://home.test:8123/', ha.post)
    expect(await flow.password('ada', 'secret')).toEqual({ step: 'done', code: 'the-code' })
    expect(ha.asked[0].url).toBe('http://home.test:8123/auth/login_flow')
    expect(ha.asked[0].body).toMatchObject({ handler: ['homeassistant', null], redirect_uri: flow.clientId })
    expect(ha.asked[1].url).toBe('http://home.test:8123/auth/login_flow/f1')
    expect(ha.asked[1].body).toEqual({ client_id: flow.clientId, username: 'ada', password: 'secret' })
  })

  it('asks for the code of the second factor, and again when it is wrong', async () => {
    const ha = home([form('init'), form('mfa'), form('mfa', { base: 'invalid_code' }), { body: { type: 'create_entry', result: 'c' } }])
    const flow = new SignInFlow('http://home.test:8123', ha.post)
    expect(await flow.password('ada', 'secret')).toEqual({ step: 'code' })
    expect(await flow.code('000 000')).toEqual({ step: 'refused', reason: 'code' })
    expect(ha.asked[2].body).toEqual({ client_id: flow.clientId, code: '000000' })
    expect(await flow.code('123456')).toEqual({ step: 'done', code: 'c' })
  })

  it('says so when the name or the password is wrong, and starts a new flow next time', async () => {
    const ha = home([form('init'), form('init', { base: 'invalid_auth' }), form('init'), { body: { type: 'create_entry', result: 'c' } }])
    const flow = new SignInFlow('http://home.test:8123', ha.post)
    expect(await flow.password('ada', 'wrong')).toEqual({ step: 'refused', reason: 'password' })
    expect(await flow.password('ada', 'secret')).toEqual({ step: 'done', code: 'c' })
    expect(ha.asked[2].url).toBe('http://home.test:8123/auth/login_flow')
  })

  it('leaves what it does not know to the page of Home Assistant', async () => {
    const choice = home([form('init'), form('select_mfa_module')])
    expect(await new SignInFlow('http://home.test:8123', choice.post).password('ada', 'secret')).toEqual({ step: 'elsewhere' })
    const noPasswords = home([{ status: 404, body: { message: 'Invalid handler specified' } }])
    expect(await new SignInFlow('http://home.test:8123', noPasswords.post).password('ada', 'secret')).toEqual({ step: 'elsewhere' })
  })

  it('tells a blocked device from a sign-in that took too long', async () => {
    const banned = home([{ status: 403, body: null }])
    expect(await new SignInFlow('http://home.test:8123', banned.post).password('ada', 'secret')).toEqual({ step: 'refused', reason: 'blocked' })
    const local = home([form('init'), { status: 403, body: { message: 'Login blocked: User cannot authenticate remotely' } }])
    expect(await new SignInFlow('http://home.test:8123', local.post).password('ada', 'secret')).toEqual({ step: 'refused', reason: 'blocked' })
    const late = home([form('init'), form('mfa'), { status: 404, body: { message: 'Invalid flow specified' } }])
    const flow = new SignInFlow('http://home.test:8123', late.post)
    await flow.password('ada', 'secret')
    expect(await flow.code('123456')).toEqual({ step: 'refused', reason: 'expired' })
    expect(await flow.code('123456')).toEqual({ step: 'refused', reason: 'expired' })
    const tooMany = home([form('init'), form('mfa'), { body: { type: 'abort', reason: 'too_many_retry' } }])
    const other = new SignInFlow('http://home.test:8123', tooMany.post)
    await other.password('ada', 'secret')
    expect(await other.code('1')).toEqual({ step: 'refused', reason: 'expired' })
  })

  it('is unreachable when nothing answers, or when what answers is not Home Assistant', async () => {
    await expect(new SignInFlow('http://nowhere.test', home([]).post).password('ada', 'secret')).rejects.toThrow('unreachable')
    const website = home([{ status: 404, body: null }])
    await expect(new SignInFlow('http://site.test', website.post).password('ada', 'secret')).rejects.toThrow('unreachable')
  })
})
