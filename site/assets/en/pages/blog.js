import { sb, $, $$, esc, ic, chrome, ago, n, skel, setTitle, CONFIGURED } from '../core.js?v=63';

chrome({ active: 'blog', tab: 'acct', search: false, ad: true });
setTitle("Home business blog for the UAE");
const K = { article: ["Guide", 'b-new'], discussion: ["Open discussion", 'b-gold'], news: ["News", 'b-ok'] };
const qt = new URLSearchParams(location.search).get('t');
let tab = ['article', 'discussion', 'news'].includes(qt) ? qt : '';
const app = $('#app');
app.innerHTML = `<div class="pagehead"><div class="wrap col" style="gap:6px"><h1 class="h2">Blog and discussions</h1><p class="small">Guides for home businesses, market news, and open discussions where we decide together.</p></div></div>
<div class="wrap col" style="padding-block:16px;gap:14px">
<div class="tabs" role="tablist" style="max-width:520px">${[['', "All"], ['article', "Guides"], ['discussion', "Discussions"], ['news', "News"]].map(([k, l]) => `<button role="tab" data-k="${k}">${l}</button>`).join('')}</div>
<div class="col" style="gap:12px" id="list">${skel(3, 120)}</div>
<div class="note n-info small">${ic('help', 15)} Have an idea or a suggestion? Write it in the <a href="/post/discussion-features"><b>services discussion</b></a>, we read every comment.</div>
</div>`;
let ALL = [];
function draw() {
  $$('[data-k]').forEach(b => b.setAttribute('aria-selected', b.dataset.k === tab));
  const list = ALL.filter(p => !tab || p.kind === tab);
  $('#list').innerHTML = list.length ? list.map(p => `<a class="card pad col" href="/post/${encodeURIComponent(p.slug)}" style="gap:8px;text-decoration:none;color:var(--ink)">
<div class="row wrapx" style="gap:6px"><span class="badge ${K[p.kind][1]}">${K[p.kind][0]}</span>${p.pinned ? `<span class="badge b-feat">${ic('star', 11, 'fill="currentColor"')} Pinned</span>` : ''}<span class="tiny muted">${ago(p.published_at || p.created_at)}</span></div>
<b style="font-size:17px;color:var(--g);line-height:1.5">${esc(p.title)}</b>
${p.excerpt ? `<span class="small muted clamp2" style="line-height:1.8">${esc(p.excerpt)}</span>` : ''}
<span class="meta tiny muted"><span>${ic('users', 14)} ${n(p.comments_count)} ${+(n(p.comments_count)) === 1 ? 'comment' : 'comments'}</span>${p.kind === 'discussion' ? `<span>${ic('check', 14)} ${n(p.votes_up)} in favour · ${n(p.votes_down)} against</span>` : ''}<span>${ic('eye', 14)} ${n(p.views)}</span></span></a>`).join('')
    : "<div class=\"card empty\"><b>No topics here yet</b></div>";
}
$$('[data-k]').forEach(b => b.onclick = () => { tab = b.dataset.k; history.replaceState(null, '', tab ? '/blog?t=' + tab : '/blog'); draw(); });
if (CONFIGURED) {
  const { data } = await sb.from('posts').select('id,slug,kind,title,excerpt,pinned,comments_count,votes_up,votes_down,views,created_at,published_at').eq('status', 'published').order('pinned', { ascending: false }).order('published_at', { ascending: false }).limit(100);
  ALL = data || [];
}
draw();
