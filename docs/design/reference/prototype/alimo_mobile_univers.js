(() => {
  const root = document.getElementById('alimo');
  const href = screen => `?screen=${screen}`;
  const tomato = 'assets/tomatoes-white.jpg';
  const pasta = 'assets/tomato-pasta-b.jpg';
  const chakchouka = 'assets/dinner-alt.jpg';
  const groceriesPhoto = 'assets/groceries.jpg';
  const character = 'assets/alimo-clair-personnage.png';
  const statuses = ['Frigo', 'Placard', 'Congélateur'];

  const link = (label, screen, kind = 'filled', mark = '') => `<a class="${kind}" href="${href(screen)}">${mark ? icon(mark) : ''}${label}</a>`;
  const quietLink = (label, screen) => `<a class="quiet-link" href="${href(screen)}">${label} ${icon('right')}</a>`;
  const title = (name, description = '') => `<header class="screen-head"><h1>${name}</h1>${description ? `<p>${description}</p>` : ''}</header>`;
  const heading = (name, action = '') => `<div class="section-row"><h2 class="group-title">${name}</h2>${action}</div>`;
  const photo = (source, alt, cls = '') => `<figure class="hero-photo ${cls}"><img src="${source}" alt="${alt}"></figure>`;
  const mark = (name, warm = false) => `<span class="row-mark${warm ? ' peach' : ''}">${icon(name)}</span>`;
  const thumb = src => `<img class="thumb" src="${src}" alt="">`;
  const row = ({name, detail, end = '', screen, visual = '', className = ''}) => {
    const body = `${visual}<span class="row-copy"><b>${name}</b>${detail ? `<small>${detail}</small>` : ''}</span>${end ? `<span class="suffix">${end}</span>` : ''}${screen ? icon('right') : ''}`;
    return screen ? `<a class="row ${className}" href="${href(screen)}">${body}</a>` : `<div class="row ${className}">${body}</div>`;
  };
  const list = rows => `<div class="row-list">${rows.join('')}</div>`;
  const menus = [['Aujourd’hui','home','today'], ['Cuisine','fridge','kitchen'], ['Repas','meal','repas'], ['Courses','basket','groceries']];
  const bottomTabs = active => `<nav class="tabs" aria-label="Navigation principale">${menus.map(([label,mark,route])=>`<a href="${href(route)}"${active===route?' aria-current="page"':''}><span class="tab-icon">${icon(mark)}</span>${label}</a>`).join('')}</nav>`;
  const appbar = (label, back = 'today', right = '') => `<header class="appbar"><a class="round" href="${href(back)}" aria-label="Retour">${icon('back')}</a><strong>${label}</strong>${right || '<span style="width:44px" aria-hidden="true"></span>'}</header>`;
  const brandbar = `<header class="top"><a class="logo" href="${href('today')}" aria-label="Alimo, accueil">alimo<b>.</b></a><a class="round" href="${href('profile')}" aria-label="Mon profil">${icon('person')}</a></header>`;
  const flow = ({label, back, body, actions = '', right = ''}) => `<div class="screen extension">${status}${appbar(label,back,right)}<div class="content body-end">${body}</div>${actions ? `<footer class="flow-actions">${actions}</footer>` : ''}${gesture}</div>`;
  const section = ({active, body}) => `<div class="screen extension">${status}<div class="content body-end">${brandbar}${body}</div>${bottomTabs(active)}${gesture}</div>`;

  const captureChoice = (name, text, checked, visual = '', unknown = false) => `<div class="row check-row${unknown?' alert':''}"><label class="check-label"><input type="checkbox" ${checked?'checked':''} ${unknown?'disabled aria-describedby="capture-bread"':''}>${visual}<span class="row-copy"><b>${name}</b><small${unknown?' id="capture-bread"':''}>${text}</small></span></label>${unknown?'<button class="quiet-link" type="button" data-action="edit-capture" style="border:0;background:transparent">Modifier</button>':''}</div>`;
  const capture = () => flow({label:'Ajouter des courses',back:'kitchen',body:
    `${title('Vérifie tes courses','Confirme les articles à ajouter à ta cuisine.')}${photo(groceriesPhoto,'Tomates, œufs et pain sur un plan de travail.')}${list([captureChoice('Tomates en grappe','4 pièces',true,thumb(tomato)),captureChoice('Œufs','6 pièces',true,mark('meal')),captureChoice('Pain','Quantité à vérifier',false,mark('basket',true),true)])}`,
    actions:`<button class="filled split" data-action="commit-capture" id="commit-capture">Ajouter 2 articles ${icon('arrow')}</button>${link('Scanner un code-barres','product','outline','code')}`});

  const inventory = zone => {
    const fridge = [row({name:'Œufs',detail:'Frigo',end:'6 pièces',visual:mark('meal')}),row({name:'Pâtes aux tomates',detail:'Reste du dîner',end:'1 portion',visual:thumb(pasta),screen:'cook'})];
    const stock = {
      'Frigo':`${heading('À utiliser bientôt')}${row({name:'Tomates en grappe',detail:'2 pièces dans ton frigo',screen:'care',visual:thumb(tomato),className:'alert standalone'})}${heading('Dans ton frigo')}${list(fridge)}`,
      'Placard':`${heading('Dans ton placard')}${list([row({name:'Pâtes',detail:'Paquet entamé',end:'350 g',visual:mark('basket')}),row({name:'Riz',detail:'Paquet fermé',end:'500 g',visual:mark('basket')})])}`,
      'Congélateur':`${heading('Dans ton congélateur')}${list([row({name:'Petits pois',detail:'Sachet entamé',end:'300 g',visual:mark('fridge')})])}`,
    };
    return `${stock[zone]}${row({name:'Vérifier cette zone',detail:'Réconcilier ce que tu as et ton inventaire',screen:'reset',visual:mark('scan'),className:'ink standalone'})}`;
  };
  const kitchen = () => section({active:'kitchen',body:`<div class="section-row">${title('Ma cuisine')}${link('Ajouter','capture','filled action-chip','plus')}</div><div class="segmented" aria-label="Zones de rangement">${statuses.map((zone,i)=>`<button data-zone="${zone}" aria-pressed="${i===0}">${zone}</button>`).join('')}</div><div id="stock-zone">${inventory('Frigo')}</div>`});

  const care = () => flow({label:'Détail du lot',back:'kitchen',body:`${photo(tomato,'Tomates rouges sur leur grappe.')}${title('Tomates en grappe','2 pièces · Frigo')}<div class="note warm">À utiliser bientôt · conserve la priorité dans ta cuisine.</div>${heading('Suivi du lot')}${list([row({name:'Emplacement',detail:'Frigo',visual:mark('fridge')}),row({name:'Date de conservation',detail:'Aucune date renseignée',visual:mark('clock')})])}${quietLink('Voir la fiche produit','product')}`,actions:`${link('Cuisiner avec ces tomates','cook','filled','meal')}<button class="outline" data-action="edit-lot">Modifier le lot</button>`});

  const cook = () => flow({label:'Cuisine guidée',back:'repas',body:`${title('Pâtes aux tomates','20 min · Pour 2 personnes')}${photo(pasta,'Assiette de pâtes aux tomates.','meal-photo')}<div id="cook-step"><p class="minor" id="step-count">Étape 2 sur 4</p>${heading('Fais revenir les tomates.')}<p class="minor" id="step-description">Ajoute les tomates à la poêle avec un filet d’huile. Remue de temps en temps.</p></div><div class="recap-strip"><button class="outline" data-action="timer">${icon('clock')} Minuteur · 5 min</button>${link('Voir le geste','academy','outline')}</div>`,actions:`<button class="filled split" data-action="next-step">Étape suivante ${icon('arrow')}</button>`});

  const summaryValues = [['energy','Énergie','1 850 kcal'],['carbs','Glucides','205 g'],['protein','Protéines','70 g'],['fat','Lipides','62 g']];
  const balance = () => flow({label:'Repas',back:'repas',body:`${title('Mon équilibre','Moyennes estimées par jour · 4 jours renseignés')}${heading('Cette semaine')}<div class="tile-grid">${summaryValues.map(([symbol,label,value])=>`<div class="category-tile"><span class="nutri-mark ${symbol}" aria-hidden="true"></span><span><b>${value}</b><small>${label}</small></span></div>`).join('')}</div>${heading('Les repas enregistrés')}${list([row({name:'Pâtes aux tomates',detail:'1 portion enregistrée',visual:thumb(pasta),screen:'cook'}),row({name:'Chakchouka',detail:'1 portion enregistrée',visual:thumb(chakchouka),screen:'discover'})])}<p class="note">Le bilan couvre les repas enregistrés cette semaine.</p>`,actions:link('Voir les repas','repas','outline')});

  const plan = () => flow({label:'Repas',back:'repas',body:`${title('Cette semaine','Prévois tes repas à partir de ta cuisine.')}${heading('Pour 2 personnes')}${list([row({name:'Pâtes aux tomates',detail:'Lundi · Dîner',visual:thumb(pasta),screen:'cook'}),row({name:'Chakchouka',detail:'Mardi · Dîner',visual:thumb(chakchouka),screen:'discover'}),row({name:'Choisir un repas',detail:'Mercredi · Dîner',visual:mark('plus'),screen:'discover'})])}<div class="note">Les ingrédients manquants peuvent rejoindre ta liste de courses.</div>`,actions:link('Voir les ingrédients manquants','groceries','filled','basket')});

  const checkShopping = (name,text,visual) => `<div class="row check-row"><label class="check-label"><input type="checkbox">${visual}<span class="row-copy"><b>${name}</b><small>${text}</small></span></label></div>`;
  const market = () => section({active:'groceries',body:`<div class="section-row">${title('Mes courses')}${link('Scanner','product','outline action-chip','scan')}</div>${heading('À acheter')}${list([checkShopping('Tomates en grappe','500 g',thumb(tomato)),checkShopping('Œufs','6 pièces',mark('meal')),checkShopping('Basilic','1 bouquet',mark('basket',true))])}<div class="measure" style="margin-top:11px"><p>Panier estimé</p><div class="value">8,60 €</div><p>3 articles · estimation de la liste</p></div>${row({name:'Mon budget',detail:'Voir les dépenses et ajuster les repas',visual:mark('basket'),screen:'budget',className:'standalone'})}`});

  const budget = () => flow({label:'Courses',back:'groceries',body:`${title('Mon budget','Cette semaine')}<div class="measure"><p>Budget prévu</p><div class="value">40 €</div><div class="bar-track" role="progressbar" aria-label="Budget dépensé" aria-valuenow="61.25" aria-valuemin="0" aria-valuemax="100"><span style="width:61.25%"></span></div><div class="price-pair"><div><b>24,50 €</b><small>Dépensés</small></div><div><b>15,50 €</b><small>Restants</small></div></div></div>${heading('Cuisiner avec tes réserves')}${list([row({name:'Pâtes aux tomates',detail:'Ingrédients disponibles',screen:'cook',visual:thumb(pasta)})])}`,actions:link('Adapter mes repas','plan','filled','meal')});

  const companion = () => flow({label:'Compagnon',back:'profile',body:`${title('Demander à Alimo')}<div class="little-guide"><div><h2>Qu’est-ce qu’on cuisine&nbsp;?</h2><p>Je peux te proposer un repas avec ce que tu as déjà.</p></div><img src="${character}" alt=""></div>${list([row({name:'Avec ce que j’ai',detail:'Voir une idée de repas',screen:'cook',visual:mark('meal')}),row({name:'En moins de 20 minutes',detail:'Choisir une recette rapide',screen:'discover',visual:mark('clock')})])}<p id="companion-reply" class="reply" aria-live="polite"></p>`,actions:`<form class="compose" id="ask-form"><input aria-label="Ta question" name="question" placeholder="Écris ta question" required><button class="filled" aria-label="Envoyer">${icon('arrow')}</button></form>`});

  const academy = () => flow({label:'Techniques',back:'cook',body:`${title('Couper des tomates')}${photo(tomato,'Tomates en grappe.','short')}${heading('Avant de les faire revenir')}${list([row({name:'Rince les tomates',detail:'Passe-les sous l’eau, puis retire le pédoncule.',visual:mark('check')}),row({name:'Coupe-les en quartiers',detail:'Pose la face coupée sur la planche pour la stabiliser.',visual:mark('check')})])}`,actions:link('Revenir à la recette','cook','filled')});

  const family = () => flow({label:'Mon foyer',back:'profile',body:`${title('Mon foyer','Cuisine et courses partagées')}<div class="family-art"><span class="big-mark">${icon('home')}</span><p>Retrouve les aliments et les achats à prévoir avec les membres de ton foyer.</p></div>${heading('Membres')}${list([row({name:'Moi',detail:'Gestion du foyer',visual:mark('person')}),row({name:'Camille',detail:'Membre',visual:mark('person',true)})])}${heading('Partagé dans le foyer')}${list([row({name:'Inventaire',screen:'kitchen',visual:mark('fridge')}),row({name:'Liste de courses',screen:'groceries',visual:mark('basket')})])}`,actions:`<button class="filled" data-action="invite">${icon('plus')} Inviter un membre</button>`});

  const recipeCard = (name, time, source, screen) => `<a class="recipe-card" style="display:block" href="${href(screen)}"><img src="${source}" alt=""><div class="caption"><span><b>${name}</b><small>${time}</small></span>${icon('right')}</div></a>`;
  const discover = () => section({active:'repas',body:`${title('Découvrir','Deux idées pour cuisiner les tomates autrement.')}${recipeCard('Chakchouka','20 min · À la poêle',chakchouka,'chakchouka')}${recipeCard('Pâtes aux tomates','20 min · Ingrédients disponibles',pasta,'cook')}${quietLink('Apprendre un geste','academy')}`});

  const repas = () => section({active:'repas',body:`${title('Repas','Trouve une idée ou prépare ta semaine.')}${recipeCard('Pâtes aux tomates','20 min · Pour 2 personnes',pasta,'cook')}${list([row({name:'Cette semaine',detail:'Planifier les prochains repas',screen:'plan',visual:mark('clock')}),row({name:'Mon équilibre',detail:'Apports estimés et repas enregistrés',screen:'balance',visual:mark('meal')}),row({name:'Découvrir',detail:'D’autres idées de repas',screen:'discover',visual:mark('basket')}),row({name:'Techniques de cuisine',detail:'S’exercer sur un geste',screen:'academy',visual:mark('check')})])}`});

  const profile = () => flow({label:'Profil',back:'today',body:`${title('Profil')}${list([row({name:'Mon foyer',detail:'Invitations et ressources partagées',screen:'family',visual:mark('home')}),row({name:'Demander à Alimo',detail:'Trouver un repas avec le stock',screen:'companion',visual:mark('meal')}),row({name:'Mon équilibre',detail:'Voir le résumé de la semaine',screen:'balance',visual:mark('check')})])}`});

  const reset = () => flow({label:'Vérifier cette zone',back:'kitchen',body:`${title('Reprendre mon frigo')}${photo(groceriesPhoto,'Aliments sur un plan de travail.')}${list([row({name:'Tomates en grappe',detail:'2 pièces · encore présentes ?',visual:thumb(tomato),screen:'care'}),row({name:'Vérifier avec la caméra',detail:'Relire les écarts avant de les confirmer',visual:mark('scan'),screen:'capture'})])}`,actions:link('Revenir à ma cuisine','kitchen','outline')});

  const chakchoukaDetail = () => flow({label:'Recette',back:'discover',body:`${title('Chakchouka','20 min · À la poêle')}${photo(chakchouka,'Chakchouka avec des œufs et des tomates.','meal-photo')}<p class="minor">Des tomates mijotées, des œufs et des épices.</p>`,actions:link('Voir d’autres recettes','discover','outline')});

  const routes = {capture,kitchen,care,cook,balance,plan,groceries:market,budget,companion,academy,family,discover,repas,profile,reset,chakchouka:chakchoukaDetail};
  const active = new URLSearchParams(location.search).get('screen');
  if (routes[active]) root.innerHTML = routes[active]();

  function showMessage(label, detail) {
    dialog.innerHTML = '<form method="dialog"><h2></h2><p></p><button class="filled">Fermer</button></form>';
    dialog.querySelector('h2').textContent = label;
    dialog.querySelector('p').textContent = detail;
    dialog.showModal();
  }

  document.addEventListener('click', event => {
    const previousLink = event.target.closest('[data-open]');
    const legacy = previousLink?.dataset.open;
    const legacyRoutes = {profile:'profile',meal:previousLink?.closest('nav')?'repas':'cook',kitchen:'kitchen',groceries:'groceries',tomatoes:'care','scan-again':'capture',other:'discover'};
    if (legacyRoutes[legacy]) {
      event.preventDefault();
      event.stopImmediatePropagation();
      location.href = legacy==='scan-again'?`${href('capture')}&mode=barcode`:href(legacyRoutes[legacy]);
      return;
    }
    const zone = event.target.closest('[data-zone]');
    if (zone) {
      for (const tab of document.querySelectorAll('[data-zone]')) tab.setAttribute('aria-pressed',String(tab===zone));
      document.getElementById('stock-zone').innerHTML = inventory(zone.dataset.zone);
      return;
    }
    const target = event.target.closest('[data-action]');
    if (!target) return;
    const action = target.dataset.action;
    if (action === 'next-step') {
      document.getElementById('step-count').textContent = 'Étape 3 sur 4';
      document.querySelector('#cook-step h2').textContent = 'Ajoute les pâtes.';
      document.getElementById('step-description').textContent = 'Mélange les pâtes cuites à la sauce tomate.';
      target.textContent = 'Terminer cette étape';
      target.dataset.action = 'finish-cook';
      return;
    }
    const details = {'edit-capture':['Quantité du pain','Cette maquette permet de confirmer les articles déjà renseignés.'],'commit-capture':['Sélection confirmée','Les articles cochés figurent dans la sélection de démonstration.'],'edit-lot':['Modifier le lot','Le détail du lot regroupe la quantité, la zone et les dates.'],timer:['Minuteur · 5 minutes','Aperçu de la commande de minuterie.'],'finish-cook':['Enregistrer les restes','Commence par indiquer combien de portions il te reste.'],invite:['Inviter un membre','L’invitation ouvre les ressources partagées du foyer.']};
    if (details[action]) showMessage(...details[action]);
  }, true);

  document.addEventListener('change', event => {
    if (active !== 'capture' || !event.target.matches('input[type=checkbox]')) return;
    const count = document.querySelectorAll('.check-label input:checked').length;
    const commit = document.getElementById('commit-capture');
    commit.disabled = count === 0;
    commit.innerHTML = `Ajouter ${count} article${count===1?'':'s'} ${icon('arrow')}`;
  });
  document.getElementById('ask-form')?.addEventListener('submit', event => {
    event.preventDefault();
    document.getElementById('companion-reply').textContent = 'Dans cet aperçu, essaie « Avec ce que j’ai » pour ouvrir une idée.';
  });
})();
