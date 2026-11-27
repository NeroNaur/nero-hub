import { marked } from 'marked'
import DOMPurify from 'dompurify'
import { youtubeId } from './materials'

marked.setOptions({ gfm: true, breaks: true })

// Adds a YouTube player under any block (paragraph, list item…) that links to a YouTube video.
// Runs AFTER sanitizing, and the iframe is built here from the 11-char video id only,
// so pasted notes can never inject their own iframes.
function addYouTubePlayers(html) {
  if (typeof DOMParser === 'undefined' || !/youtu/i.test(html)) return html
  const doc = new DOMParser().parseFromString(`<div>${html}</div>`, 'text/html')
  const root = doc.body.firstChild
  const done = new Set()
  for (const a of root.querySelectorAll('a[href]')) {
    const id = youtubeId(a.getAttribute('href'))
    if (!id) continue
    a.setAttribute('target', '_blank')
    a.setAttribute('rel', 'noopener')
    let block = a
    while (block.parentElement && block.parentElement !== root && !/^(P|LI|BLOCKQUOTE|TD|H[1-6])$/.test(block.tagName)) block = block.parentElement
    const key = id + '@' + [...root.querySelectorAll('*')].indexOf(block)
    if (done.has(key)) continue
    done.add(key)
    const wrap = doc.createElement('div')
    wrap.className = 'yt-embed'
    const f = doc.createElement('iframe')
    f.src = `https://www.youtube-nocookie.com/embed/${id}`
    f.title = 'YouTube video'
    f.loading = 'lazy'
    f.setAttribute('allow', 'accelerometer; clipboard-write; encrypted-media; gyroscope; picture-in-picture; fullscreen')
    f.setAttribute('allowfullscreen', '')
    f.setAttribute('referrerpolicy', 'strict-origin-when-cross-origin')
    wrap.appendChild(f)
    if (block.tagName === 'TD' || block.tagName === 'LI') block.appendChild(wrap)
    else block.after(wrap)
  }
  return root.innerHTML
}

export function renderMarkdown(src) {
  return addYouTubePlayers(DOMPurify.sanitize(marked.parse(src || '')))
}
