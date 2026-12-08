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
      grande.href = a.dataset.foto;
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
