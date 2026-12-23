/**
 * Question Service
 * Handles question display and navigation
 */

// Escape HTML special characters so literal angle brackets (e.g. <unknown>, <html>) render as text
function escapeHtml(str) {
    return str
        .replace(/&/g, '&amp;')
        .replace(/</g, '&lt;')
        .replace(/>/g, '&gt;');
}

// Process question content to improve formatting and highlighting
function processQuestionContent(content) {
    if (!content) return '';

    const normalized = content.replace(/\r\n/g, '\n');

    // 1. Extract fenced code blocks before inline parsing / line splitting
    const codeBlocks = [];
    const withPlaceholders = normalized.replace(
        /^[ \t]*```[a-zA-Z0-9_-]*[ \t]*\n([\s\S]*?)^[ \t]*```[ \t]*$/gm,
        (_, rawBody) => {
            const trimmedEnd = rawBody.replace(/\n$/, '');
            const rawLines = trimmedEnd.split('\n');
            const nonEmpty = rawLines.filter((l) => l.trim().length > 0);
            const minIndent = nonEmpty.length
                ? Math.min(...nonEmpty.map((l) => (l.match(/^[ \t]*/) || [''])[0].length))
                : 0;
            const dedented = rawLines
                .map((l) => (l.length >= minIndent ? l.slice(minIndent) : l))
                .join('\n');
            const idx = codeBlocks.length;
            codeBlocks.push(`<pre class="code-block" title="Click to copy"><code>${escapeHtml(dedented)}</code></pre>`);
            return `\n@@CODEBLOCK_${idx}@@\n`;
        }
    );

    // 2. Inline formatter: escape HTML first, stash inline code before bold/italic
    const formatInline = (text) => {
        let s = escapeHtml(text);
        const inlines = [];
        s = s.replace(/`([^`]+)`/g, (_, code) => {
            const idx = inlines.length;
            inlines.push(`<span class="inline-code" title="Click to copy">${code}</span>`);
            return `@@INLINE_${idx}@@`;
        });
        s = s.replace(/\*\*([^*]+)\*\*/g, '<strong>$1</strong>');
        s = s.replace(/(^|[^*])\*([^\s*](?:[^*\n]*[^\s*])?)\*(?!\*)/g, '$1<em>$2</em>');
        s = s.replace(/@@INLINE_(\d+)@@/g, (_, idx) => inlines[Number(idx)]);
        return s;
    };

    // 3. Parse lines into structured HTML blocks
    const lines = withPlaceholders.split('\n');
    const html = [];
    let listType = null; // null | 'ol' | 'ul'
    let liOpen = false;
    let subUlOpen = false;

    const closeSubUl = () => {
        if (subUlOpen) {
            html.push('</ul>');
            subUlOpen = false;
        }
    };

    const closeLi = () => {
        closeSubUl();
        if (liOpen) {
            html.push('</li>');
            liOpen = false;
        }
    };

    const closeList = () => {
        closeLi();
        if (listType) {
            html.push(listType === 'ol' ? '</ol>' : '</ul>');
            listType = null;
        }
    };

    const nextNonEmptyLine = (start) => {
        for (let j = start; j < lines.length; j++) {
            if (lines[j].trim().length > 0) return lines[j];
        }
        return null;
    };

    for (let i = 0; i < lines.length; i++) {
        const rawLine = lines[i];
        const trimmed = rawLine.trim();

        if (!trimmed) {
            const next = nextNonEmptyLine(i + 1);
            if (!next) {
                closeList();
                continue;
            }
            const nextTrim = next.trim();
            const continuesSameList =
                (listType === 'ol' && /^\s*\d+\.\s+/.test(next)) ||
                (listType === 'ul' && /^[-*]\s+/.test(nextTrim));
            const belongsToOpenLi =
                liOpen && (/^[ \t]{2,}[-*]\s+/.test(next) || /^@@CODEBLOCK_\d+@@$/.test(nextTrim));
            if (!continuesSameList && !belongsToOpenLi) {
                closeList();
            }
            continue;
        }

        const cbMatch = trimmed.match(/^@@CODEBLOCK_(\d+)@@$/);
        if (cbMatch) {
            closeSubUl();
            const blockHtml = codeBlocks[Number(cbMatch[1])];
            if (liOpen) {
                html.push(blockHtml);
            } else {
                closeList();
                html.push(blockHtml);
            }
            continue;
        }

        const subBulletMatch = rawLine.match(/^[ \t]{2,}[-*]\s+(.*)$/);
        if (subBulletMatch && liOpen) {
            if (!subUlOpen) {
                html.push('<ul>');
                subUlOpen = true;
            }
            html.push(`<li>${formatInline(subBulletMatch[1])}</li>`);
            continue;
        }

        const olMatch = rawLine.match(/^\s*\d+\.\s+(.*)$/);
        if (olMatch) {
            if (listType !== 'ol') {
                closeList();
                html.push('<ol class="requirements">');
                listType = 'ol';
            } else {
                closeLi();
            }
            html.push(`<li>${formatInline(olMatch[1])}`);
            liOpen = true;
            continue;
        }

        const ulMatch = trimmed.match(/^[-*]\s+(.*)$/);
        if (ulMatch) {
            if (listType !== 'ul') {
                closeList();
                html.push('<ul class="requirements">');
                listType = 'ul';
            } else {
                closeLi();
            }
            html.push(`<li>${formatInline(ulMatch[1])}`);
            liOpen = true;
            continue;
        }

        closeList();
        html.push(`<p>${formatInline(trimmed)}</p>`);
    }

    closeList();
    return html.join('\n');
}

// Generate question content HTML
function generateQuestionContent(question) {
    try {
        // Get original data
        const originalData = question.originalData || {};
        const machineHostname = originalData.machineHostname || 'N/A';
        const contextLine = originalData.context
            ? `<div class="mb-3"><strong>Kubernetes context:</strong> <span class="inline-code" title="Click to copy">kubectl config use-context ${escapeHtml(originalData.context)}</span></div>`
            : '';
        const namespace = originalData.namespace || 'N/A';
        const namespaceHtml = (namespace && namespace !== 'N/A')
            ? `<span class="inline-code" title="Click to copy">${namespace}</span>`
            : `<span class="text-muted">${namespace}</span>`;
        const concepts = originalData.concepts || [];
        const conceptsString = concepts.join(', ');
        
        // Format question content with improved styling
        const formattedQuestionContent = processQuestionContent(question.content);
        
        // Create formatted content with minimal layout
        return `
            <div class="d-flex flex-column" style="height: 100%;">
                <div class="question-header">
                    
                    <div class="mb-3">
                        <strong>Solve this question on instance:</strong> <span class="inline-code" title="Click to copy">ssh ${machineHostname}</span>
                    </div>
                    ${contextLine}
                    
                    <div class="mb-3">
                        <strong>Namespace:</strong> ${namespaceHtml}
                    </div>
                    
                    <div class="mb-3">
                        <strong>Concepts:</strong> <span class="text-primary">${conceptsString}</span>
                    </div>
                    
                    <hr class="my-3">
                </div>
                
                <div class="question-body">
                    ${formattedQuestionContent}
                </div>
                
                <div class="action-buttons-container mt-auto">
                    <div class="d-flex justify-content-between py-2">
                        <button class="btn ${question.flagged ? 'btn-warning' : 'btn-outline-warning'}" id="flagQuestionBtn">
                            <svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" fill="currentColor" class="bi bi-flag${question.flagged ? '-fill' : ''} me-2" viewBox="0 0 16 16">
                                <path d="M14.778.085A.5.5 0 0 1 15 .5V8a.5.5 0 0 1-.314.464L14.5 8l.186.464-.003.001-.006.003-.023.009a12.435 12.435 0 0 1-.397.15c-.264.095-.631.223-1.047.35-.816.252-1.879.523-2.71.523-.847 0-1.548-.28-2.158-.525l-.028-.01C7.68 8.71 7.14 8.5 6.5 8.5c-.7 0-1.638.23-2.437.477A19.626 19.626 0 0 0 3 9.342V15.5a.5.5 0 0 1-1 0V.5a.5.5 0 0 1 1 0v.282c.226-.079.496-.17.79-.26C4.606.272 5.67 0 6.5 0c.84 0 1.524.277 2.121.519l.043.018C9.286.788 9.828 1 10.5 1c.7 0 1.638-.23 2.437-.477a19.587 19.587 0 0 0 1.349-.476l.019-.007.004-.002h.001"/>
                            </svg>
                            ${question.flagged ? 'Flagged' : 'Flag for review'}
                        </button>
                        <button class="btn btn-success" id="nextQuestionBtn">
                            Satisfied with answer
                            <svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" fill="currentColor" class="bi bi-arrow-right ms-2" viewBox="0 0 16 16">
                                <path fill-rule="evenodd" d="M1 8a.5.5 0 0 1 .5-.5h11.793l-3.147-3.146a.5.5 0 0 1 .708-.708l4 4a.5.5 0 0 1 0 .708l-4 4a.5.5 0 0 1-.708-.708L13.293 8.5H1.5A.5.5 0 0 1 1 8z"/>
                            </svg>
                        </button>
                    </div>
                </div>
            </div>
        `;
    } catch (error) {
        console.error('Error generating question content:', error);
        return '<div class="alert alert-danger">Error displaying question content. Please try refreshing the page.</div>';
    }
}

// Transform API response to question objects
function transformQuestionsFromApi(data) {
    if (data.questions && Array.isArray(data.questions)) {
        // Transform the questions to match our expected format
        return data.questions.map(q => ({
            id: q.id,
            content: q.question || '', // Map 'question' field to 'content'
            title: `Question ${q.id}`,  // Create a title from the ID
            originalData: q, // Keep original data for reference if needed
            flagged: false // Add flagged status property
        }));
    }
    return [];
}

// Update question dropdown
function updateQuestionDropdown(questionsArray, dropdownMenu, currentId, onQuestionSelect) {
    // Clear existing dropdown items
    dropdownMenu.innerHTML = '';
    
    // Add items for each question
    questionsArray.forEach((question) => {
        const li = document.createElement('li');
        const a = document.createElement('a');
        a.className = 'dropdown-item';
        a.href = '#';
        a.dataset.question = question.id;
        a.textContent = `Question ${question.id}`;
        
        // Add flag icon if question is flagged
        if (question.flagged) {
            const flagIcon = document.createElement('span');
            flagIcon.className = 'flag-icon ms-2';
            flagIcon.innerHTML = '<svg xmlns="http://www.w3.org/2000/svg" width="12" height="12" fill="currentColor" class="bi bi-flag-fill text-warning" viewBox="0 0 16 16"><path d="M14.778.085A.5.5 0 0 1 15 .5V8a.5.5 0 0 1-.314.464L14.5 8l.186.464-.003.001-.006.003-.023.009a12.435 12.435 0 0 1-.397.15c-.264.095-.631.223-1.047.35-.816.252-1.879.523-2.71.523-.847 0-1.548-.28-2.158-.525l-.028-.01C7.68 8.71 7.14 8.5 6.5 8.5c-.7 0-1.638.23-2.437.477A19.626 19.626 0 0 0 3 9.342V15.5a.5.5 0 0 1-1 0V.5a.5.5 0 0 1 1 0v.282c.226-.079.496-.17.79-.26C4.606.272 5.67 0 6.5 0c.84 0 1.524.277 2.121.519l.043.018C9.286.788 9.828 1 10.5 1c.7 0 1.638-.23 2.437-.477a19.587 19.587 0 0 0 1.349-.476l.019-.007.004-.002h.001"/></svg>';
            a.appendChild(flagIcon);
        }
        
        // Add click event
        a.addEventListener('click', function(e) {
            e.preventDefault();
            const clickedQuestionId = this.dataset.question;
            if (onQuestionSelect) {
                onQuestionSelect(clickedQuestionId);
            }
        });
        
        li.appendChild(a);
        dropdownMenu.appendChild(li);
    });
}

// Render a collapsible question prompt block for results/answers views
function renderQuestionPromptBlock(questionData, options = {}) {
    if (!questionData || !questionData.question) {
        return '';
    }

    const {
        summaryLabel = 'Question Prompt',
        open = true,
        className = 'question-prompt'
    } = options;

    const metaItems = [];
    const hasValue = (val) => val !== undefined && val !== null && String(val).trim() !== '' && String(val).trim() !== 'N/A';

    if (hasValue(questionData.machineHostname)) {
        metaItems.push(
            `<span class="question-meta-item"><strong>Instance:</strong> <span class="inline-code" title="Click to copy">ssh ${escapeHtml(String(questionData.machineHostname))}</span></span>`
        );
    }

    if (hasValue(questionData.context)) {
        metaItems.push(
            `<span class="question-meta-item"><strong>Context:</strong> <span class="inline-code" title="Click to copy">kubectl config use-context ${escapeHtml(String(questionData.context))}</span></span>`
        );
    }

    if (hasValue(questionData.namespace)) {
        metaItems.push(
            `<span class="question-meta-item"><strong>Namespace:</strong> <span class="inline-code" title="Click to copy">${escapeHtml(String(questionData.namespace))}</span></span>`
        );
    }

    if (Array.isArray(questionData.concepts) && questionData.concepts.length > 0) {
        metaItems.push(
            `<span class="question-meta-item"><strong>Concepts:</strong> <span>${questionData.concepts.map((c) => escapeHtml(String(c))).join(', ')}</span></span>`
        );
    }

    const metaHtml = metaItems.length > 0
        ? `<div class="question-prompt-meta">${metaItems.join('')}</div>`
        : '';

    return `
        <details class="${escapeHtml(className)}"${open ? ' open' : ''}>
            <summary class="question-prompt-summary">
                <i class="fas fa-file-alt"></i>
                <span>${escapeHtml(summaryLabel)}</span>
            </summary>
            <div class="question-prompt-content">
                ${metaHtml}
                <div class="question-prompt-body">${processQuestionContent(questionData.question)}</div>
            </div>
        </details>
    `;
}

export {
    escapeHtml,
    processQuestionContent,
    generateQuestionContent,
    renderQuestionPromptBlock,
    transformQuestionsFromApi,
    updateQuestionDropdown
}; 
