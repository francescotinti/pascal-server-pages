// Galleria del prodotto: le miniature cambiano la foto principale, la foto principale si apre
// ingrandita sopra la pagina. Senza questo file tutto funziona lo stesso, con collegamenti normali.
(function () {
  var grande = document.getElementById('grande');
  if (!grande) return;
  var img = grande.querySelector('img');
  document.querySelectorAll('.miniature a').forEach(function (a) {
    a.addEventListener('click', function (e) {
      e.preventDefault();
      img.src = a.dataset.foto;
      grande.href = a.dataset.foto + '/grande';
      document.querySelectorAll('.miniature a').forEach(function (b) { b.classList.remove('qui'); });
      a.classList.add('qui');
    });
  });
  grande.addEventListener('click', function (e) {
    e.preventDefault();
    var velo = document.createElement('div');
    velo.className = 'velo';
    velo.setAttribute('role', 'dialog');
    velo.setAttribute('aria-label', 'Foto ingrandita');
    var foto = document.createElement('img');
    foto.src = grande.href;
    foto.alt = img.alt;
    velo.appendChild(foto);
    function chiudi() { velo.remove(); document.removeEventListener('keydown', tasto); }
    function tasto(ev) { if (ev.key === 'Escape') chiudi(); }
    velo.addEventListener('click', chiudi);
    document.addEventListener('keydown', tasto);
    document.body.appendChild(velo);
  });
})();

// «Aggiungi al carrello» senza cambiare pagina: il modulo va al controller che risponde JSON
// (/api/carrello). Senza questo file il modulo va a /carrello, come sempre.
(function () {
  document.querySelectorAll('form[data-api]').forEach(function (f) {
    f.addEventListener('submit', function (e) {
      if (e.submitter && e.submitter.name === 'vai') return;
      e.preventDefault();
      fetch(f.dataset.api, { method: 'POST', body: new URLSearchParams(new FormData(f)), credentials: 'same-origin' })
        .then(function (r) { if (!r.ok) throw new Error(r.status); return r.json(); })
        .then(function (d) {
          var c = document.getElementById('pezzi');
          if (c) c.textContent = d.pezzi;
          var m = document.getElementById('esito');
          if (m) m.textContent = d.avviso || 'Aggiunto al carrello.';
        })
        .catch(function () { f.submit(); });
    });
  });
})();
