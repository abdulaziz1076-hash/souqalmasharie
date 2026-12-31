import { sb, $, $$, esc, ic, chrome, qs, ago, n, md, toast, busy, errMsg, myRole, share, confirmBox, setTitle, CONFIGURED, pathParam, DL } from '../core.js?v=63';
import { SEO, SEO_EN } from '../../js/seo.js?v=63';

chrome({ active: 'blog', tab: 'acct', search: false, ad: true });
const app = $('#app');
const K = { article: ["Guide", 'b-new'], discussion: ["Open discussion", 'b-gold'], news: ["News", 'b-ok'] };
const R = { merchant: ["Store owner", 'b-trust'], admin: ["Admin", 'b-feat'], customer: ['', ''] };
let P, ROLE, MY = 0;
app.innerHTML = `<div class="wrap" style="max-width:820px;padding-top:18px"><div class="sk" style="height:60px;margin-bottom:12px"></div><div class="sk" style="height:400px"></div></div>`;

async function init() {
  const { data } = await sb.from('posts').select('*').eq('slug', pathParam('post') || qs('s') || '').maybeSingle();
  if (!data) { setTitle("Not found"); app.innerHTML = "<div class=\"wrap sec\"><div class=\"card empty\"><b>Topic not found</b><div style=\"margin-top:12px\"><a class=\"btn btn-p\" href=\"/blog\">Blog</a></div></div></div>"; return; }
  P = data;
  const own = (document.documentElement.lang === 'en' ? SEO_EN : SEO).post, seo = Object.hasOwn(own, P.slug) ? own[P.slug] : [P.title, P.excerpt];
  setTitle(seo[0]);
  const mdesc = document.querySelector('meta[name=description]'); if (mdesc && seo[1]) mdesc.content = seo[1];
  ROLE = await myRole().catch(() => null);
  if (ROLE) { const { data: v } = await sb.from('post_votes').select('value').eq('post_id', P.id).maybeSingle(); MY = v?.value || 0; }
  sb.rpc('post_view', { p_post: P.id }).then(() => {}, () => {});
  render(); comments();
}
function votes() {
  return `<div class="card pad col" style="gap:10px;background:#FFFBF2;border-color:#F1DEB0"><b class="h3" style="font-size:15px">What do you think?</b>
<div class="g sm-2" style="gap:8px"><button class="btn ${MY === 1 ? 'btn-p' : 'btn-l'}" data-v="1">${ic('check', 18)} In favour (${n(P.votes_up)})</button><button class="btn ${MY === -1 ? 'btn-bad' : 'btn-l'}" data-v="-1">${ic('x', 18)} Against (${n(P.votes_down)})</button></div>
${ROLE ? "<span class=\"tiny muted\">You can change your vote any time. Write your reason in the comments.</span>" : `<span class="tiny muted"><a href="/login?next=${encodeURIComponent('/post/' + P.slug)}">Log in</a> to vote and comment.</span>`}</div>`;
}
function render() {
  app.innerHTML = `<article class="wrap col" style="max-width:820px;padding-block:18px;gap:14px">
<nav class="small muted"><a href="/blog">Blog</a> / ${K[P.kind][0]}</nav>
<header class="col" style="gap:8px"><div class="row wrapx" style="gap:6px"><span class="badge ${K[P.kind][1]}">${K[P.kind][0]}</span><span class="tiny muted">${new Date(P.published_at || P.created_at).toLocaleDateString(DL, { day: 'numeric', month: 'long', year: 'numeric' })} · ${n(P.views)} ${+(n(P.views)) === 1 ? 'view' : 'views'}</span></div>
<h1 class="h1" style="font-size:26px;line-height:1.5">${esc(P.title)}</h1>${P.excerpt ? `<p class="lead" style="margin:0">${esc(P.excerpt)}</p>` : ''}</header>
${P.cover_url ? `<img src="${esc(P.cover_url)}" alt="" style="width:100%;border-radius:16px">` : ''}
<div class="card pad prose">${md(P.body)}</div>
${P.kind === 'discussion' ? `<div id="votes">${votes()}</div>` : ''}
<div class="row wrapx" style="gap:8px"><button class="btn btn-l btn-sm" id="sh">${ic('share', 16)} Share</button></div>
<section class="card pad col" style="gap:12px" aria-labelledby="ch"><h2 class="h3" id="ch">Comments (<span id="cc">${n(P.comments_count)}</span>)</h2>
${P.allow_comments ? (ROLE ? `<form class="col" id="cf" style="gap:8px"><label class="sr" for="cb">Your comment</label><textarea class="textarea" id="cb" maxlength="1500" placeholder="${P.kind === 'discussion' ? "Write your opinion or suggestion" : "Have a question or something useful to add?"}" style="min-height:90px"></textarea><div class="row between"><span class="tiny muted">Shown with your first name${ROLE.store ? " (or your store’s name)" : ''}. Please be respectful 🌿</span><button class="btn btn-p btn-sm">Send</button></div></form>`
      : `<div class="note n-info small">${ic('user', 15)} <a href="/login?next=${encodeURIComponent('/post/' + P.slug)}"><b>Log in</b></a> or <a href="/login?mode=signup&next=${encodeURIComponent('/post/' + P.slug)}"><b>Create an account</b></a> to comment. It takes a minute.</div>`) : "<div class=\"note small\">Comments are closed on this topic.</div>"}
<div id="cl" class="col"></div></section>
<a href="/blog" class="small" style="text-align:center">All topics</a></article>`;
  $('#sh').onclick = () => share(P.title, location.href, P.excerpt || '');
  bindVotes();
  const f = $('#cf'); if (f) f.onsubmit = async e => {
    e.preventDefault(); const body = $('#cb').value.trim(); if (body.length < 2) return toast("Write your comment", true);
    const b = e.submitter; busy(b, true); const { error } = await sb.rpc('add_comment', { p_post: P.id, p_body: body }); busy(b, false);
    if (error) return toast(errMsg(error), true);
    $('#cb').value = ''; P.comments_count++; $('#cc').textContent = n(P.comments_count); toast("Your comment was added"); comments();
  };
}
function bindVotes() {
  $$('[data-v]').forEach(b => b.onclick = async () => {
    if (!ROLE) { location.href = '/login?next=' + encodeURIComponent('/post/' + P.slug); return; }
    const v = +b.dataset.v === MY ? 0 : +b.dataset.v;
    const { data, error } = await sb.rpc('vote_post', { p_post: P.id, p_value: v });
    if (error) return toast(errMsg(error), true);
    MY = data.mine; P.votes_up = data.up; P.votes_down = data.down; $('#votes').innerHTML = votes(); bindVotes();
  });
}
async function comments() {
  const { data } = await sb.from('post_comments').select('id,author,role,body,created_at,user_id').eq('post_id', P.id).order('created_at', { ascending: true }).limit(300);
  $('#cl').innerHTML = (data || []).length ? data.map(c => `<div class="review"><div class="row between"><span class="row" style="gap:6px"><b class="small">${esc(c.author)}</b>${R[c.role][0] ? `<span class="badge ${R[c.role][1]}">${R[c.role][0]}</span>` : ''}</span><span class="tiny muted">${ago(c.created_at)}${ROLE && c.user_id === ROLE.uid ? ` · <button class="link tiny" data-del="${c.id}" style="color:var(--bad)">Delete</button>` : ''}</span></div><p class="small" style="margin:0;line-height:1.9;white-space:pre-line">${esc(c.body)}</p></div>`).join('')
    : "<p class=\"small muted\" style=\"margin:0\">No comments yet. Be the first.</p>";
  $$('[data-del]').forEach(b => b.onclick = async () => { if (!await confirmBox("Delete your comment?", "Delete", true)) return; const { error } = await sb.from('post_comments').delete().eq('id', b.dataset.del); if (error) return toast(errMsg(error), true); toast("Deleted"); comments(); });
}
const st = document.createElement('style');
st.textContent = '.prose{line-height:2;color:var(--ink2);font-size:15.5px}.prose h2,.prose h3{margin:18px 0 6px;color:var(--g)}.prose p{margin:0 0 12px}.prose ul,.prose ol{margin:0 0 12px;padding-inline-start:22px}.prose li{margin-bottom:4px}.prose a{color:var(--g);font-weight:700}.prose .tbl td,.prose .tbl th{font-size:13px;vertical-align:top}';
document.head.appendChild(st);
if (CONFIGURED) init();
