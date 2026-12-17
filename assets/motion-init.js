(function () {
    'use strict';

    function initNavbarScroll(lenis) {
        const navbar = document.getElementById('navbar');
        if (!navbar || navbar.dataset.scrollBound === '1') return;
        navbar.dataset.scrollBound = '1';

        let lastY = window.scrollY || window.pageYOffset || 0;
        const onScroll = (currentY) => {
            const y = typeof currentY === 'number' ? currentY : (window.scrollY || window.pageYOffset || 0);
            const mobileMenu = document.getElementById('mobile-menu');
            if (mobileMenu && !mobileMenu.classList.contains('hidden')) {
                lastY = y;
                return;
            }
            if (y <= 80 || y < lastY - 4) {
                navbar.classList.remove('-translate-y-28', 'opacity-0', 'pointer-events-none');
            } else if (y > lastY + 4 && y > 80) {
                navbar.classList.add('-translate-y-28', 'opacity-0', 'pointer-events-none');
            }
            lastY = y;
        };

        if (lenis && typeof lenis.on === 'function') {
            lenis.on('scroll', (e) => onScroll(e.scroll));
        } else {
            window.addEventListener('scroll', () => onScroll(), { passive: true });
        }
    }

    function initMobileDock() {
        const btn = document.getElementById('mobile-anggota-btn');
        const sheet = document.getElementById('mobile-anggota-sheet');
        if (!btn || !sheet || btn.dataset.dockBound === '1') return;
        btn.dataset.dockBound = '1';

        const closeSheet = () => {
            sheet.classList.add('hidden');
            sheet.classList.remove('flex');
            btn.setAttribute('aria-expanded', 'false');
        };

        btn.addEventListener('click', (e) => {
            e.stopPropagation();
            const isHidden = sheet.classList.contains('hidden');
            if (isHidden) {
                sheet.classList.remove('hidden');
                sheet.classList.add('flex');
                btn.setAttribute('aria-expanded', 'true');
            } else {
                closeSheet();
            }
        });

        document.addEventListener('click', (e) => {
            const dock = document.getElementById('mobile-dock');
            if (dock && !dock.contains(e.target)) {
                closeSheet();
            }
        });

        document.addEventListener('keydown', (e) => {
            if (e.key === 'Escape') closeSheet();
        });
    }

    const prefersReduced = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
    if (prefersReduced) {
        document.addEventListener('DOMContentLoaded', () => {
            initNavbarScroll(null);
            initMobileDock();
        });
        return;
    }

    function injectEnhancedStyles() {
        if (document.getElementById('dema-motion-css')) return;
        const style = document.createElement('style');
        style.id = 'dema-motion-css';
        style.textContent = [
            'html.lenis, html.lenis body { height: auto; }',
            '.lenis.lenis-smooth { scroll-behavior: auto !important; }',
            '.lenis.lenis-smooth [data-lenis-prevent] { overscroll-behavior: contain; }',
            '.lenis.lenis-stopped { overflow: clip; }',
            '.magic-card { position: relative; overflow: hidden; }',
            '.magic-card::before { content: ""; position: absolute; inset: 0; pointer-events: none; opacity: 0; transition: opacity 0.25s ease; background: radial-gradient(320px circle at var(--mx, 50%) var(--my, 50%), rgba(127, 1, 31, 0.065), transparent 70%); }',
            '.magic-card:hover::before { opacity: 1; }',
            '.shiny-cta { position: relative; overflow: hidden; }',
            '.shiny-cta::after { content: ""; position: absolute; inset: 0; transform: translateX(-120%) skewX(-20deg); background: linear-gradient(90deg, transparent, rgba(255,255,255,0.45), transparent); transition: transform 0.65s ease; pointer-events: none; }',
            '.shiny-cta:hover::after { transform: translateX(120%) skewX(-20deg); }',
            '.bg-dot-subtle { background-image: radial-gradient(rgba(34, 3, 10, 0.08) 1px, transparent 1px); background-size: 24px 24px; }'
        ].join('\n');
        document.head.appendChild(style);
    }

    function initLenis(gsapRef, stRef) {
        if (typeof window.Lenis !== 'function') return null;
        injectEnhancedStyles();
        const lenis = new window.Lenis({
            duration: 1.15,
            easing: (t) => Math.min(1, 1.001 - Math.pow(2, -10 * t)),
            smoothWheel: true
        });
        window.__lenis = lenis;

        if (gsapRef && stRef) {
            lenis.on('scroll', stRef.update);
            gsapRef.ticker.add((time) => lenis.raf(time * 1000));
            gsapRef.ticker.lagSmoothing(0);
        } else {
            function raf(time) {
                lenis.raf(time);
                requestAnimationFrame(raf);
            }
            requestAnimationFrame(raf);
        }

        document.querySelectorAll('a[href^="#"]').forEach((anchor) => {
            anchor.addEventListener('click', (e) => {
                const hash = anchor.getAttribute('href');
                if (!hash || hash === '#') return;
                const target = document.querySelector(hash);
                if (!target) return;
                e.preventDefault();
                lenis.scrollTo(target, { offset: -96 });
            });
        });

        return lenis;
    }

    function initGsap() {
        const gsapRef = window.gsap;
        const stRef = window.ScrollTrigger;
        if (!gsapRef) return { gsapRef: null, stRef: null };
        if (stRef) gsapRef.registerPlugin(stRef);

        const hero = document.querySelector('section:first-of-type');
        if (hero) {
            const heroTargets = hero.querySelectorAll('.relative.z-10 > div > *, .relative.z-10 > *');
            const uniqueTargets = Array.from(new Set(heroTargets)).filter((el) => !el.classList.contains('lg:col-span-7'));
            if (uniqueTargets.length > 0) {
                gsapRef.from(uniqueTargets.slice(0, 6), {
                    y: 18,
                    opacity: 0,
                    filter: 'blur(6px)',
                    duration: 0.72,
                    stagger: 0.08,
                    ease: 'power3.out',
                    clearProps: 'transform,opacity,filter'
                });
            }

            if (stRef) {
                const bgImg = hero.querySelector('img[src*="foto-"]');
                if (bgImg) {
                    gsapRef.to(bgImg, {
                        yPercent: 12,
                        ease: 'none',
                        scrollTrigger: {
                            trigger: hero,
                            start: 'top top',
                            end: 'bottom top',
                            scrub: true
                        }
                    });
                }
            }
        }

        if (stRef) {
            document.querySelectorAll('section:not(:first-of-type) h2').forEach((heading) => {
                gsapRef.from(heading, {
                    y: 16,
                    opacity: 0,
                    duration: 0.6,
                    ease: 'power2.out',
                    clearProps: 'transform,opacity',
                    scrollTrigger: {
                        trigger: heading,
                        start: 'top 90%',
                        once: true
                    }
                });
            });
        }

        return { gsapRef, stRef };
    }

    function initMotion() {
        const M = window.Motion;
        if (!M || typeof M.animate !== 'function') return;

        if (typeof M.inView === 'function') {
            const portraits = document.querySelectorAll('.portrait-wrap');
            if (portraits.length > 0) {
                M.inView('.portrait-wrap', (info) => {
                    M.animate(info.target, { opacity: [0.35, 1], y: [14, 0] }, { duration: 0.45, easing: 'ease-out' });
                }, { amount: 0.15 });
            }
        }

        if (window.matchMedia && window.matchMedia('(hover: hover)').matches) {
            document.querySelectorAll('a[href="/sakti"].bg-accent, a[href="/form-sakti"]').forEach((cta) => {
                cta.classList.add('shiny-cta');
            });

            document.querySelectorAll('#struktur a, .bg-white.rounded-2xl.border').forEach((card) => {
                card.classList.add('magic-card');
                card.addEventListener('pointermove', (e) => {
                    const rect = card.getBoundingClientRect();
                    card.style.setProperty('--mx', `${e.clientX - rect.left}px`);
                    card.style.setProperty('--my', `${e.clientY - rect.top}px`);
                }, { passive: true });
            });

            const tactileEls = document.querySelectorAll('#struktur a, a[href="/sakti"].bg-accent, a[href="/form-sakti"]');
            tactileEls.forEach((el) => {
                el.addEventListener('pointerenter', () => {
                    M.animate(el, { y: -2 }, { type: 'spring', stiffness: 420, damping: 28 });
                });
                el.addEventListener('pointerleave', () => {
                    M.animate(el, { y: 0 }, { type: 'spring', stiffness: 420, damping: 28 });
                });
            });
        }
    }

    document.addEventListener('DOMContentLoaded', () => {
        const { gsapRef, stRef } = initGsap();
        const lenis = initLenis(gsapRef, stRef);
        initNavbarScroll(lenis);
        initMobileDock();
        initMotion();
    });
})();
