(() => {
  const A = globalThis.alimo;
  const e = A.escape;
  const root = document.getElementById('alimo');
  const url = (screen,params={}) => `?${new URLSearchParams({screen,...params})}`;
  const query = new URLSearchParams(location.search);
  const active = query.get('screen') || 'walkthrough';
  const currentLot = () => A.state.lots.find(lot=>lot.id===(query.get('lot') || 'tomates'));
  const tomato='assets/tomatoes-white.jpg';
  const dateSource='https://www.economie.gouv.fr/dgccrf/les-fiches-pratiques/date-limite-de-consommation-et-date-de-durabilite-minimale-ce-que-vous-devez-savoir';
  const recallSource='https://rappel.conso.gouv.fr/';
  const endpoint='https://data.economie.gouv.fr/api/explore/v2.1/catalog/datasets/rappelconso-v2-gtin-trie/records';
  const recipes=A.recipes;
  const tabsFor = (selected) => `<nav class="tabs" aria-label="Navigation principale">${[['today','home','Aujourd’hui'],['kitchen','fridge','Cuisine'],['repas','meal','Repas'],['groceries','basket','Courses']].map(([screen,mark,label])=>`<a href="${url(screen)}"${selected===screen?' aria-current="page"':''}><span class="tab-icon">${icon(mark)}</span>${label}</a>`).join('')}</nav>`;
  const link = (label,screen,cls='filled',params={},glyph='') => `<a class="${cls}" href="${url(screen,params)}">${glyph?icon(glyph):''}${label}</a>`;
  const btn = (label,action,cls='filled',data='')=>`<button type="button" class="${cls}" data-proto="${action}" ${data}>${label}</button>`;
  const title = (label,hint='')=>`<header class="screen-head"><h1>${label}</h1>${hint?`<p>${hint}</p>`:''}</header>`;
  const section = label=>`<h2 class="group-title">${label}</h2>`;
  const photo = (image,alt,extra='')=>`<figure class="hero-photo ${extra}"><img src="${image}" alt="${alt}"></figure>`;
  const thumb = image=>`<img class="thumb" src="${image}" alt="">`;
  const mark = glyph=>`<span class="row-mark">${icon(glyph)}</span>`;
  const note = (text,warm=false)=>`<p class="note${warm?' warm':''}">${text}</p>`;
  const rows = entries=>`<div class="row-list">${entries.join('')}</div>`;
  function row(name,details='',screen='',options={}){
    const body=`${options.visual||''}<span class="row-copy"><b>${name}</b>${details?`<small>${details}</small>`:''}</span>${options.suffix?`<span class="suffix">${options.suffix}</span>`:''}${screen?icon('right'):''}`;
    return screen?`<a class="row ${options.className||''}" href="${url(screen,options.params)}">${body}</a>`:`<div class="row ${options.className||''}">${body}</div>`;
  }
  const label = (name,input)=>`<label>${name}${input}</label>`;
  const field = (name,type='text',value='',props='')=>`<input name="${name}" type="${type}" value="${e(value)}" ${props}>`;
  const select = (name,options,selected='')=>`<select name="${name}">${options.map(option=>{const [key,label]=Array.isArray(option)?option:[option,option];return `<option value="${e(key)}"${selected===key?' selected':''}>${e(label)}</option>`;}).join('')}</select>`;
  const frame = ({label,body,back='today',backParams={},actions='',tab=''})=>`<div class="screen extension">${status}<header class="appbar"><a class="round" href="${url(back,backParams)}" aria-label="Retour">${icon('back')}</a><strong>${label}</strong><a class="round" href="${url('alerts')}" aria-label="Alertes et rappels">${icon('clock')}</a></header><div class="content body-end">${body}</div>${actions?`<footer class="flow-actions">${actions}</footer>`:''}${tab?tabsFor(tab):''}${gesture}</div>`;
  const feedback = '<p class="minor reply" id="proto-feedback" role="status" aria-live="polite"></p>';
  const tell = text=>{const element=document.getElementById('proto-feedback');if(element)element.textContent=text;};
  function formDialog(heading,fields,save,cta='Enregistrer'){
    dialog.classList.add('alimo-modal');
    dialog.innerHTML=`<form><h2>${heading}</h2>${fields}<p class="minor" role="status"></p><button class="filled" type="submit">${cta}</button><button class="outline" type="button" data-proto="close-dialog">Annuler</button></form>`;
    dialog.querySelector('form').addEventListener('submit',event=>{
      event.preventDefault();
      const error=save(Object.fromEntries(new FormData(event.currentTarget)));
      if(error)dialog.querySelector('[role=status]').textContent=error;
      else if(dialog.open)dialog.close();
    });
    if(!dialog.open)dialog.showModal();
  }
  function normalizeLot(values){
    return {name:values.name.trim(),amount:Number(values.amount),unit:values.unit,location:values.location,dateType:values.dateType,expiry:values.dateType?values.expiry:'',lotNumber:values.lotNumber?.trim()||'',gtin:values.gtin?.replace(/\D/g,'')||''};
  }
  function lotFields(lot){
    return `${label('Aliment',field('name','text',lot.name,'required maxlength="90"'))}<div class="form-columns">${label('Quantité',field('amount','number',lot.amount,'required min="0.01" max="100000" step="0.01"'))}${label('Unité',select('unit',A.amountUnits,lot.unit||'pièces'))}</div>${label('Emplacement',select('location',A.locations,lot.location||'Frigo'))}<div class="form-columns">${label('Type de date',select('dateType',[['','Non renseigné'],['DLC','DLC'],['DDM','DDM']],lot.dateType||''))}${label('Date sur l’emballage',field('expiry','date',lot.expiry))}</div>${label('Numéro de lot',field('lotNumber','text',lot.lotNumber,'maxlength="56"'))}${label('Code-barres',field('gtin','text',lot.gtin,'inputmode="numeric" maxlength="14"'))}`;
  }
  function editLot(lot={name:'',amount:1,unit:'pièces',location:'Frigo'},onSave=null){
    formDialog(lot.id?'Modifier le lot':'Ajouter un aliment',lotFields(lot),values=>{
      const clean=normalizeLot(values);
      if(!clean.name||!Number.isFinite(clean.amount)||clean.amount<=0) return 'Renseigne un nom et une quantité positive.';
      if(clean.dateType&&!clean.expiry) return 'Renseigne la date ou sélectionne « Non renseigné ».';
      if(onSave){onSave(clean);return;}
      if(lot.id){A.saveLot(lot.id,clean);location.href=url('care',{lot:lot.id});}
      else {const [saved]=A.addLots([clean]);location.href=url('care',{lot:saved.id});}
    });
  }
  const displayAmount = lot => `${A.number(lot.amount)} ${e(lot.unit)}`;
  const visual = lot => /tomate/i.test(lot.name)?thumb(tomato):/pâtes aux/i.test(lot.name)?thumb(recipes.pasta.photo):mark('fridge');
  const personalReminders = () => A.state.lots.filter(lot=>lot.amount>0 && lot.reminderOn).sort((a,b)=>a.reminderOn.localeCompare(b.reminderOn));
  function kitchen(){
    const zone=A.locations.includes(query.get('zone'))?query.get('zone'):'Frigo';
    const stock=A.state.lots.filter(lot=>lot.location===zone&&lot.amount>0);
    const inZone = lot=>row(e(lot.name),[displayAmount(lot),lot.expiry?`${lot.dateType} · ${A.showDate(lot.expiry)}`:''].filter(Boolean).join(' · '),'care',{params:{lot:lot.id},visual:visual(lot),className:lot.priority?'alert':''});
    return frame({label:'Cuisine',tab:'kitchen',body:`<div class="section-row">${title('Ma cuisine')}${link('Ajouter','capture','filled action-chip',{},'plus')}</div><div class="segmented" aria-label="Zones">${A.locations.map(place=>`<a class="quiet-link" href="${url('kitchen',{zone:place})}"${place===zone?' aria-current="page" style="font-weight:800;text-decoration:underline"':''}>${place}</a>`).join('')}</div>${section(zone)}${stock.length?rows(stock.map(inZone)):note('Cette zone est vide. Tu peux y ajouter un aliment.')}${row('Vérifier cette zone','Réconcilier ce que tu as et ton inventaire','reset',{params:{zone},visual:mark('scan'),className:'ink standalone'})}${link('Dates et alertes','alerts','outline',{},'clock')}`});
  }
  function care(){
    const lot=currentLot();
    if(!lot)return frame({label:'Détail du lot',back:'kitchen',body:title('Lot introuvable'),actions:link('Ma cuisine','kitchen')});
    const alerts=A.dateAlerts().includes(lot)?note(`${lot.dateType} · ${A.showDate(lot.expiry)}`,true):'';
    return frame({label:'Détail du lot',back:'kitchen',backParams:{zone:lot.location},body:`${/tomate/i.test(lot.name)?photo(tomato,'Tomates en grappe.','short'):''}${title(e(lot.name),`${displayAmount(lot)} · ${e(lot.location)}`)}${alerts}${section('Dates du lot')}${rows([row('Date sur l’emballage',lot.expiry?`${lot.dateType} · ${A.showDate(lot.expiry)}`:'Non renseignée'),row('Numéro de lot',e(lot.lotNumber)||'Non renseigné'),row('Ajouté',A.showDate(lot.added))])}${section('Dates d’opération')}${lot.entries.length?rows([...lot.entries].reverse().map(entry=>row(A.events[entry.type]||'Opération',A.showDate(entry.date)))):note('Aucune opération enregistrée.')}${lot.reminderOn?note(`Rappel personnel : ${A.showDate(lot.reminderOn)} · ${e(lot.reminderLabel||'Vérifier le lot')}`):''}${/tomate/i.test(lot.name)?link('Voir la fiche produit','product','quiet-link'):''}`,actions:`${btn('Enregistrer une opération','lot-operation')}${btn('Modifier le lot ou sa date','edit-lot','outline')}`});
  }
  function operation(){
    const lot=currentLot();
    formDialog('Date d’opération',`${label('Opération',select('type',[['ouverture','Ouverture'],['congelation','Congélation'],['decongelation','Décongélation'],['consommation','Consommation'],['perte','Perte'],['rangement','Déplacement']]))}${label('Date réelle de l’opération',field('day','date',A.date(),`required max="${A.date()}"`))}${label(`Quantité en ${e(lot.unit)} pour consommation ou perte`,field('quantity','number',lot.amount,`step="0.01" min="0.01" max="${lot.amount}"`))}${label('Nouvelle zone pour un déplacement',select('location',A.locations,lot.location))}${label('Rappel personnel (facultatif)',field('reminderOn','date',lot.reminderOn||'',`min="${A.date()}"`))}<p class="minor">Le rappel personnel utilise la date que tu choisis.</p>`,values=>{
      const limited=['consommation','perte'].includes(values.type);
      if(!A.logLot(lot.id,{...values,quantity:limited?Number(values.quantity):lot.amount})) return 'Vérifie la quantité et la date.';
      A.mutate(()=>{lot.reminderOn=values.reminderOn;lot.reminderLabel=values.reminderOn?`Vérifier le lot après l’opération « ${A.events[values.type].toLocaleLowerCase('fr')} »`:'';});
      paint();
    });
    const form=dialog.querySelector('form');
    const sync=()=>{
      form.elements.quantity.closest('label').hidden=!['consommation','perte'].includes(form.elements.type.value);
      form.elements.location.closest('label').hidden=form.elements.type.value!=='rangement';
    };
    form.elements.type.addEventListener('change',sync);sync();
  }
  function resetZone(){
    const zone=A.locations.includes(query.get('zone'))?query.get('zone'):'Frigo';
    const lots=A.state.lots.filter(lot=>lot.location===zone&&lot.amount>0);
    return frame({label:'Vérifier cette zone',back:'kitchen',body:`${title(`Réconcilier · ${zone}`,'Corrige un lot ou ajoute les aliments que tu retrouves.')}${lots.length?rows(lots.map(lot=>row(e(lot.name),displayAmount(lot),'care',{params:{lot:lot.id},visual:visual(lot)}))):note('Aucun lot à vérifier dans cette zone.')}`,actions:link('Vérifier avec la caméra','capture','filled',{mode:'video',zone},'scan')});
  }

  const rowsForAlerts = list=>list.length?rows(list.map(lot=>row(e(lot.name),`${lot.dateType} · ${A.showDate(lot.expiry)} · ${e(lot.location)}`,'care',{params:{lot:lot.id},visual:mark('clock'),className:'alert'}))):note('Aucune date à signaler dans la fenêtre configurée.');
  const alerts = ()=>frame({label:'Alertes',body:`${title('Alertes et rappels','Retrouve les dates de tes lots et les fiches publiques.')}${section('Dates alimentaires')}${rowsForAlerts(A.dateAlerts())}${section('Rappels personnels')}${personalReminders().length?rows(personalReminders().map(lot=>row(e(lot.name),`${A.showDate(lot.reminderOn)} · ${e(lot.reminderLabel)}`,'care',{params:{lot:lot.id},visual:mark('clock')}))):note('Pour créer un rappel, ouvre un lot et enregistre une opération.')}${row('Réglages des notifications','Anticipation, heure et essai','notifications',{visual:mark('clock'),className:'standalone'})}${section('Rappels sanitaires')}${row('RappelConso','Avis officiels et recherche par code-barres','recalls',{visual:mark('scan'),className:'standalone'})}<a class="quiet-link" href="${dateSource}" target="_blank" rel="noopener">Comprendre DLC et DDM ${icon('right')}</a>`});
  const toggle = (name,text,checked)=>`<label class="toggle-line"><input type="checkbox" name="${name}" ${checked?'checked':''}> ${text}</label>`;
  const notifications = ()=>{
    const settings=A.state.preferences;
    return frame({label:'Alertes',back:'alerts',body:`${title('Notifications','Les alertes internes se mettent à jour tant que cet aperçu est ouvert.')}<form class="form-grid" id="settings-form">${toggle('dateAlerts','Rappels de DLC et DDM',settings.dateAlerts)}${label('Combien de jours avant la date ?',select('days',[['0','Le jour même'],['1','1 jour avant'],['2','2 jours avant'],['3','3 jours avant'],['7','7 jours avant']],String(settings.days)))}${label('Heure locale du rappel',field('hour','time',settings.hour,'required'))}${toggle('official','Afficher le volet des rappels publics',settings.official)}<button class="filled">Enregistrer</button></form>${feedback}${btn('Autoriser les notifications du navigateur','notify-permission','outline')}${btn('Envoyer une notification de test','notify-test','outline')}<p class="minor" style="margin-top:7px">La notification système dépend du navigateur et de son autorisation. Après fermeture, cet HTML ne programme aucune notification.</p>`});
  };

  function relevantRecall(record){
    const safe=typeof record.lien_vers_la_fiche_rappel==='string'&&record.lien_vers_la_fiche_rappel.startsWith('https://rappel.conso.gouv.fr/');
    if(!safe)return '';
    return `<a class="row" href="${e(record.lien_vers_la_fiche_rappel).replace(/\/interne$/,'')}" target="_blank" rel="noopener"><span class="row-copy"><b>${e(record.libelle)}</b><small>${e(record.marque_produit||'RappelConso')} · ${A.showDate(record.date_publication?.slice(0,10))}</small></span>${icon('right')}</a>`;
  }
  function recallScreen(){
    const snapshot=globalThis.alimoRecallSnapshot;
    return frame({label:'Rappels sanitaires',back:'alerts',body:`${title('RappelConso','Les résultats proviennent de la DGCCRF. Vérifie le lot et les consignes sur chaque fiche.')}${A.state.preferences.official?'':note('Le volet des rappels publics est masqué dans tes réglages.') }<form id="recall-form" class="form-grid">${label('Code-barres',field('gtin','text','','inputmode="numeric" pattern="[0-9]{8,14}" maxlength="14" required'))}<button class="filled">Chercher les fiches associées</button></form>${feedback}<div id="recall-results">${A.state.preferences.official?`${section('Avis alimentaires récents')}<p class="minor">Relevé officiel du ${A.showDate(snapshot?.recorded?.slice(0,10))}.</p>${rows((snapshot?.results||[]).map(relevantRecall).filter(Boolean))}`:''}</div>${btn('Actualiser les avis officiels','recall-refresh','outline')}<a class="quiet-link" href="${recallSource}" target="_blank" rel="noopener">Ouvrir RappelConso ${icon('right')}</a>`});
  }
  async function fetchRecalls(gtin=''){
    if(gtin && !/^\d{8,14}$/.test(gtin)) return;
    tell('Consultation du registre officiel…');
    const params=new URLSearchParams({where:`categorie_produit="alimentation"${gtin?` and gtin=${Number(gtin)}`:''}`,order_by:'date_publication desc',limit:'30'});
    try{
      const response=await fetch(`${endpoint}?${params}`,{signal:AbortSignal.timeout(9000)});
      if(!response.ok) throw new Error('Données indisponibles');
      const result=await response.json();
      const unique=new Map();
      for(const row of result.results||[]) if(!unique.has(row.numero_fiche)) unique.set(row.numero_fiche,row);
      const matches=[...unique.values()].slice(0,8).map(relevantRecall).filter(Boolean);
      document.getElementById('recall-results').innerHTML=section(gtin?'Fiches pour ce code-barres':'Avis alimentaires récents')+(matches.length?rows(matches):note('Aucune fiche trouvée pour cette recherche. Ce résultat ne garantit pas l’absence de rappel.'));
      tell(gtin?'Code-barres rapproché. Vérifie encore le numéro de lot sur la fiche officielle.':'Avis officiels actualisés.');
    }catch{tell('Registre inaccessible ici. Ouvre RappelConso pour faire la recherche en ligne.');}
  }

  function groceries(){
    const data=A.state.shopping;
    const estimate=data.filter(item=>item.cents>0).reduce((sum,item)=>sum+item.cents,0);
    return frame({label:'Courses',tab:'groceries',body:`${title('Mes courses')}${link('Scanner un produit','capture','outline',{mode:'barcode'},'scan')}${section('Liste de courses')}${data.length?rows(data.map(item=>`<div class="row check-row"><label class="check-label"><input type="checkbox" data-shop-item="${e(item.id)}" ${item.done?'checked':''}><span class="row-copy"><b>${e(item.name)}</b><small>${A.number(item.amount)} ${e(item.unit)}</small></span></label>${item.cents?`<span class="suffix">${A.euro(item.cents)}</span>`:''}<button type="button" class="quiet-link" data-proto="edit-shop" data-id="${e(item.id)}" style="border:0;background:#fff" aria-label="Modifier ${e(item.name)}">Modifier</button></div>`)):note('Ta liste est vide.')}${note(`Panier estimé : ${A.euro(estimate)}${data.some(item=>!item.cents)?' · Certains prix manquent.':''}`)}${row('Mon budget','Plafond et achats enregistrés','budget',{visual:mark('basket'),className:'standalone'})}`,actions:`${btn('Ajouter un article','edit-shop')}${btn('Enregistrer les achats cochés','record-purchase','outline')}`});
  }
  function editShopping(item){
    formDialog('Article de courses',`${label('Aliment',field('name','text',item?.name,'required maxlength="90"'))}<div class="form-columns">${label('Quantité',field('amount','number',item?.amount||1,'required min="0.01" max="100000" step="0.01"'))}${label('Unité',select('unit',A.amountUnits,item?.unit||'pièces'))}</div>${label('Prix du total (€)',field('euro','number',item?.cents?item.cents/100:'','min="0" max="2000" step="0.01"'))}`,values=>{
      const clean={name:values.name.trim(),amount:Number(values.amount),unit:values.unit,cents:Math.round(Number(values.euro)*100)};
      if(!clean.name||clean.amount<=0)return 'Renseigne un nom et une quantité positive.';
      A.mutate(data=>{if(item?.id)Object.assign(item,clean);else data.shopping.push({id:A.id(),done:false,...clean});});
      paint();
    });
  }
  const budget=()=>frame({label:'Courses',back:'groceries',body:`${title('Mon budget','Données de démonstration et achats que tu enregistres.') }<div class="measure"><p>Budget prévu</p><div class="value">${A.euro(A.state.budget)}</div><div class="bar-track" role="progressbar" aria-label="Budget dépensé" aria-valuemin="0" aria-valuemax="100" aria-valuenow="${Math.min(100,Math.round(A.state.spent/A.state.budget*100))}"><span style="width:${Math.min(100,A.state.spent/A.state.budget*100)}%"></span></div><div class="price-pair"><div><b>${A.euro(A.state.spent)}</b><small>Dépensés</small></div><div><b>${A.euro(Math.abs(A.state.budget-A.state.spent))}</b><small>${A.state.budget>=A.state.spent?'Restants':'Au-dessus du budget'}</small></div></div></div>${btn('Modifier le budget','edit-budget','outline')}${section('Repas avec tes réserves')}${rows(Object.entries(recipes).map(([id,recipe])=>row(recipe.name,recipeAvailability(id),'cook',{params:{recipe:id},visual:thumb(recipe.photo)})))}`,actions:link('Voir mes courses','groceries','outline')});
  function ingredientLots(key){
    const reference=A.state.lots.find(lot=>lot.id===key);
    if(!reference)return [];
    return A.state.lots.filter(lot=>lot.amount>0&&lot.unit===reference.unit&&lot.name.trim().toLocaleLowerCase('fr')===reference.name.trim().toLocaleLowerCase('fr')&&lot.location!=='Congélateur'&&!(lot.dateType==='DLC'&&lot.expiry&&lot.expiry<A.date()));
  }
  const ingredientAmount=key=>ingredientLots(key).reduce((sum,lot)=>sum+lot.amount,0);
  function recipeAvailability(id){
    const missing=recipes[id].ingredients.filter(([key,amount])=>ingredientAmount(key)<amount);
    return missing.length?`${missing.length} ingrédient${missing.length===1?'':'s'} à compléter`:'Ingrédients disponibles';
  }
  const activeRecipe = ()=>Object.hasOwn(recipes,query.get('recipe'))?query.get('recipe'):active==='chakchouka'?'shakshuka':'pasta';
  let recipeStep=0;
  const cook = ()=>{
    const id=activeRecipe(),recipe=recipes[id];
    const ingredients=recipe.ingredients.map(([lotId,amount])=>{const lot=A.state.lots.find(item=>item.id===lotId);return row(e(lot?.name||lotId),`${A.number(amount)} ${e(lot?.unit||'pièces')}${ingredientAmount(lotId)<amount?' · À compléter':''}`);});
    return frame({label:'Cuisine guidée',back:'repas',body:`${title(recipe.name,`${recipe.minutes} min · Pour 2 personnes`)}${photo(recipe.photo,recipe.name,'short meal-photo')}${section(`Étape ${recipeStep+1} sur ${recipe.steps.length}`)}<p class="minor">${recipe.steps[recipeStep]}</p><div class="recap-strip">${recipeStep>0?btn('Précédente','step-back','outline'):link('Techniques','academy','outline')}${btn('Minuteur 5 min','timer','outline')}</div>${feedback}${section('Ingrédients')}${rows(ingredients)}`,actions:`${recipeStep<recipe.steps.length-1?btn('Étape suivante','step-next'):btn('Enregistrer le repas et les restes','finish-meal')}${btn('Mettre au planning','plan-edit','outline')}`});
  };
  const repas=()=>frame({label:'Repas',tab:'repas',body:`${title('Repas','Trouve une idée ou prépare ta semaine.')}${photo(recipes.pasta.photo,'Pâtes aux tomates.','short')}${rows([row('Cuisiner avec ce que j’ai',recipeAvailability('pasta'),'cook',{visual:thumb(recipes.pasta.photo)}),row('Cette semaine','Prévoir les repas','plan',{visual:mark('clock')}),row('Mon équilibre','Voir les repas déclarés','balance',{visual:mark('meal')}),row('Découvrir','Choisir une autre recette','discover',{visual:mark('basket')}),row('Techniques de cuisine','Voir les gestes','academy',{visual:mark('check')})])}`});
  const plan=()=>frame({label:'Repas',back:'repas',body:`${title('Cette semaine','Planifie un repas par créneau.')}${A.state.plans.length?rows([...A.state.plans].sort((a,b)=>a.day.localeCompare(b.day)).map(item=>`<div class="row">${thumb(recipes[item.recipe].photo)}<span class="row-copy"><b>${recipes[item.recipe].name}</b><small>${A.showDate(item.day)} · ${item.portions} portions</small></span>${btn('Modifier','plan-edit','outline',`data-id="${e(item.id)}"`)}</div>`)):note('Aucun repas prévu.')}`,actions:`${btn('Planifier un repas','plan-edit')}${btn('Ajouter les manquants aux courses','plan-shopping','outline')}`});
  function editPlan(entry){
    formDialog('Planifier un repas',`${label('Jour',field('day','date',entry?.day||A.date(),'required'))}${label('Recette',select('recipe',Object.entries(recipes).map(([id,x])=>[id,x.name]),entry?.recipe||activeRecipe()))}${label('Nombre de portions',field('portions','number',entry?.portions||2,'required min="1" max="12" step="1"'))}`,values=>{
      const item={day:values.day,recipe:values.recipe,portions:Number(values.portions)};
      A.mutate(data=>{if(entry)Object.assign(entry,item);else data.plans.push({id:A.id(),...item});});
      location.href=url('plan');
    });
  }
  function completeMeal(){
    const id=activeRecipe(), recipe=recipes[id];
    formDialog('Repas et restes',`${label('Portions mangées',field('eaten','number',1,'required min="0" max="12" step="1"'))}${label('Portions restantes',field('left','number',1,'required min="0" max="12" step="1"'))}${label('Rangement des restes',select('location',A.locations,'Frigo'))}${toggle('deduct','Déduire les ingrédients de cette recette du stock',true)}`,values=>{
      const eaten=Number(values.eaten), left=Number(values.left), total=eaten+left;
      if(!total)return 'Indique au moins une portion.';
      const required=recipe.ingredients.map(([lotId,amount])=>[lotId,amount*total/2]);
      if(values.deduct&&required.some(([lotId,amount])=>ingredientAmount(lotId)<amount))return 'Certains ingrédients manquent dans le stock. Corrige-le ou décoche la déduction.';
      A.mutate(data=>{
        if(values.deduct) for(const [lotId,amount] of required){
          let remaining=amount;
          for(const lot of ingredientLots(lotId)){
            if(remaining<=0)break;
            const used=Math.min(lot.amount,remaining);
            lot.amount-=used;remaining-=used;lot.entries.push({type:'consommation',date:A.date(),quantity:used});
          }
        }
        if(eaten)data.meals.unshift({recipe:id,portions:eaten,day:A.date()});
      });
      if(left) A.addLots([{name:recipe.name,amount:left,unit:'portions',location:values.location}]);
      location.href=url('balance');
    });
  }
  const balance=()=>{
    const summary=A.nutritionForMeals();
    return frame({label:'Repas',back:'repas',body:`${title('Mon équilibre','Énergie indicative des repas déclarés dans ce prototype.')}<div class="measure"><p>Repas déclarés</p><div class="value">${summary.count}</div><p>Énergie estimée : ${A.number(summary.energy)} kcal sur ces repas.</p></div>${A.state.meals.length?rows(A.state.meals.map(meal=>row(recipes[meal.recipe].name,`${meal.portions} portion(s) · ${A.showDate(meal.day)}`,'cook',{params:{recipe:meal.recipe},visual:thumb(recipes[meal.recipe].photo)}))):note('Aucun repas réel saisi dans cette session. Termine une recette pour alimenter le bilan.')}`,actions:link('Voir les recettes','repas','outline')});
  };
  const academy=()=>frame({label:'Techniques',back:'repas',body:`${title('Couper des tomates')}${photo(tomato,'Tomates en grappe.','short')}${rows([row('1. Rince les tomates','Retire le pédoncule.'),row('2. Stabilise la tomate','Pose la face coupée côté planche.'),row('3. Coupe les quartiers')])}${A.state.learned.includes('tomates')?note('Geste enregistré.'):btn('Marquer le geste comme vu','lesson-seen','outline')}`,actions:link('Revenir à la recette','cook')});
  const family=()=>frame({label:'Mon foyer',back:'profile',body:`${title('Mon foyer','Le partage en ligne est représenté par une liste locale dans cet aperçu.')}${section('Membres')}${rows(A.state.members.map(member=>row(e(member.name),e(member.role),'',{visual:mark('person')})))}${section('Espaces du foyer')}${rows([row('Inventaire','Consulter le stock','kitchen',{visual:mark('fridge')}),row('Liste de courses','Consulter la liste','groceries',{visual:mark('basket')})])}`,actions:btn('Préparer une invitation','invite')});
  const companion=()=>frame({label:'Compagnon',back:'profile',body:`${title('Demander à Alimo')}<div class="little-guide"><div><h2>Qu’est-ce qu’on cuisine&nbsp;?</h2><p>Je peux te proposer un repas selon le stock de cette démonstration.</p></div><img src="assets/alimo-clair-personnage.png" alt=""></div><form id="companion-form" class="form-grid">${label('Ta question',field('question','text','','required maxlength="160" placeholder="Ex. quoi faire avec mes tomates ?"'))}<button class="filled">Demander</button></form>${feedback}<div id="companion-results"></div>`,actions:link('Voir les recettes','repas','outline')});
  const discover=()=>frame({label:'Repas',tab:'repas',back:'repas',body:`${title('Découvrir','Deux recettes à ouvrir et à essayer.')}${Object.entries(recipes).map(([id,recipe])=>`<a class="recipe-card" style="display:block" href="${url('cook',{recipe:id})}"><img src="${recipe.photo}" alt=""><div class="caption"><span><b>${recipe.name}</b><small>${recipe.minutes} min · ${recipeAvailability(id)}</small></span>${icon('right')}</div></a>`).join('')}`});
  const welcome=()=>`<div class="screen extension">${status}<div class="content welcome-body"><header class="top"><a class="logo" href="${url('today')}" aria-label="Alimo, accueil">alimo<b>.</b></a></header><div class="welcome-art"><img src="assets/alimo-clair-personnage.png" alt="Une personne tient une tomate et un sac de courses."></div><section class="welcome-copy"><h1>Cuisine avec<br>ce que tu as.</h1><p>Montre ce que tu as chez toi. Alimo t’aide à trouver quoi cuisiner.</p></section><div class="welcome-actions">${btn('Se connecter','welcome-login','outline')}${link('Commencer','today','filled',{},'arrow')}</div></div>${gesture}</div>`;
  const allGroups=[['Observer et ranger',[['Bienvenue','welcome'],['Aujourd’hui','today'],['Capture','capture'],['Ma cuisine','kitchen'],['Fiche produit','product'],['Détail du lot','care'],['Réconcilier une zone','reset']]],['Dates et sécurité alimentaire',[['Dates et alertes','alerts'],['Réglages et test de notification','notifications'],['Rappels publics RappelConso','recalls']]],['Préparer les repas',[['Repas','repas'],['Cuisine guidée','cook'],['Mon équilibre','balance'],['Techniques','academy'],['Découvrir','discover']]],['Prévoir les achats',[['Cette semaine','plan'],['Mes courses','groceries'],['Mon budget','budget']]],['Foyer',[['Mon foyer','family'],['Demander à Alimo','companion']]]];
  const walkthrough=()=>frame({label:'Aperçu Alimo',back:'today',body:`${title('Tous les écrans','Parcours de démonstration mobile. Les modifications restent dans ce navigateur lorsque son stockage le permet.')}${allGroups.map(([group,links])=>section(group)+rows(links.map(([label,route])=>row(label,'',route)))).join('')}`});
  const profile=()=>frame({label:'Profil',back:'today',body:`${title('Profil')}${rows([row('Tous les écrans','Parcours complet de test','walkthrough',{visual:mark('home')}),row('Mon foyer','Membres et espaces partagés','family',{visual:mark('person')}),row('Alertes et rappels','Dates, notifications et avis officiels','alerts',{visual:mark('clock')}),row('Demander à Alimo','Suggestions à partir du stock','companion',{visual:mark('meal')})])}`});

  const routes={walkthrough,welcome,kitchen,care,reset:resetZone,alerts,notifications,recalls:recallScreen,groceries,budget,repas,meal:cook,cook,plan,balance,academy,family,companion,discover,profile,chakchouka:cook};
  function paint(){if(routes[active])root.innerHTML=routes[active]();}
  paint();
  if(active==='today'){const scan=root.querySelector('.quick-action.scan');if(scan)scan.href=url('capture',{mode:'barcode'});}
  function addPlanNeeds(){
    const needs=new Map();
    for (const meal of A.state.plans) {
      for (const [ingredient, amount] of recipes[meal.recipe].ingredients) needs.set(ingredient,(needs.get(ingredient)||0)+amount*meal.portions/2);
    }
    A.mutate(data=>{
      for (const [ingredient,total] of needs) {
        const stock=data.lots.find(item=>item.id===ingredient);
        const amount=total-ingredientAmount(ingredient);
        if(amount<=0)continue;
        const name=stock?.name||ingredient;
        const existing=data.shopping.find(item=>item.name===name&&!item.done);
        if(existing)existing.amount=Math.max(existing.amount,amount);
        else data.shopping.push({id:A.id(),name,amount,unit:stock?.unit||'pièces',cents:0,done:false});
      }
    });
    location.href=url('groceries');
  }
  function sendNotification(name,text){
    if(!('Notification' in window)||Notification.permission!=='granted')return false;
    try {new Notification(name,{body:text,tag:'alimo-'+name});return true;}catch{return false;}
  }
  function checkDateNotices(){
    if(!A.state.preferences.notifications)return;
    const now=new Date();
    const time=`${String(now.getHours()).padStart(2,'0')}:${String(now.getMinutes()).padStart(2,'0')}`;
    if(time<A.state.preferences.hour)return;
    for(const lot of A.dateAlerts()){
      const delivery=`${lot.id}-${lot.expiry}`;
      if(!A.state.delivered[delivery]&&sendNotification('Date à vérifier',`${lot.name} · ${lot.dateType} · ${A.showDate(lot.expiry)}`))A.mutate(data=>{data.delivered[delivery]=true;});
    }
    for(const lot of personalReminders().filter(item=>item.reminderOn===A.date())){
      const delivery=`operation-${lot.id}-${lot.reminderOn}`;
      if(!A.state.delivered[delivery]&&sendNotification('Rappel personnel',`${lot.name} · ${lot.reminderLabel}`)) A.mutate(data=>{data.delivered[delivery]=true;});
    }
  }
  checkDateNotices();
  setInterval(checkDateNotices,30000);

  document.addEventListener('click',async event=>{
    const element=event.target.closest('[data-proto],[data-open="purchase"],[data-open="list"],[data-open="scan-again"]');
    if(!element)return;
    if(element.dataset.open){
      event.preventDefault();event.stopImmediatePropagation();
      if(element.dataset.open==='scan-again'){location.href=url('capture',{mode:'barcode'});return;}
      if(element.dataset.open==='purchase') editLot({name:'Tomates en grappe',amount:1,unit:'paquets',location:'Frigo'});
      else editShopping({name:'Tomates en grappe',amount:1,unit:'paquets'});
      return;
    }
    const action=element.dataset.proto;
    if(action==='welcome-login')showInfo('Connexion','Les données de cet aperçu sont enregistrées dans ton navigateur. Ferme cette fenêtre et choisis « Commencer » pour explorer la démo.');
    if(action==='close-dialog')dialog.close();
    if(action==='edit-lot')editLot(currentLot());
    if(action==='lot-operation')operation();
    if(action==='edit-shop')editShopping(A.state.shopping.find(item=>item.id===element.dataset.id));
    if(action==='record-purchase'){
      const checked=A.state.shopping.filter(item=>item.done);
      if(!checked.length){showInfo('Courses','Coche les articles réellement achetés avant de les enregistrer.');return;}
      formDialog('Confirmer les achats',`<p>${checked.length} article(s) cochés. Tu peux ensuite les ranger dans ta cuisine.</p>${label('Total réellement payé (€)',field('total','number',checked.reduce((sum,item)=>sum+item.cents,0)/100,'required min="0" max="2000" step="0.01"'))}`,values=>{
        A.mutate(data=>{
          data.spent+=Math.round(Number(values.total)*100);
          data.pendingPurchase.push(...checked.map(({id,name,amount,unit})=>({id,name,amount,unit})));
          data.shopping=data.shopping.filter(item=>!checked.includes(item));
        });
        location.href=url('capture',{mode:'manual',from:'purchase'});
      });
    }
    if(action==='edit-budget')formDialog('Budget de la semaine',label('Montant (€)',field('value','number',A.state.budget/100,'required min="1" max="10000" step="0.01"')),values=>{A.mutate(data=>{data.budget=Math.round(Number(values.value)*100);});paint();});
    if(action==='plan-edit')editPlan(A.state.plans.find(item=>item.id===element.dataset.id));
    if(action==='plan-shopping')addPlanNeeds();
    if(action==='step-next'){recipeStep++;paint();}
    if(action==='step-back'){recipeStep--;paint();}
    if(action==='finish-meal')completeMeal();
    if(action==='timer')startTimer();
    if(action==='lesson-seen'){A.mutate(data=>{if(!data.learned.includes('tomates'))data.learned.push('tomates');});paint();}
    if(action==='invite')formDialog('Ajouter un membre local',`${label('Nom affiché',field('name','text','','required maxlength="48"'))}<p>Aucun message d’invitation ne part de ce prototype.</p>`,values=>{const name=values.name.trim();if(!name)return 'Indique un nom.';A.mutate(data=>data.members.push({name,role:'Membre local'}));paint();});
    if(action==='recall-refresh')fetchRecalls();
    if(action==='notify-permission'){
      if(!('Notification' in window)||!window.isSecureContext){tell('Notifications système indisponibles ici. Le centre Alertes reste accessible.');return;}
      try{const permission=await Notification.requestPermission();A.mutate(data=>data.preferences.notifications=permission==='granted');tell(permission==='granted'?'Notifications autorisées par le navigateur.':'Autorisation non accordée. Le centre Alertes reste accessible.');}catch{tell('Le navigateur n’a pas proposé l’autorisation.');}
    }
    if(action==='notify-test')tell(sendNotification('Alimo · Test','Voici une notification de test.')?'Notification système envoyée.':'Test dans l’application affiché ici. La notification système nécessite une autorisation compatible.');
  },true);

  function showInfo(title,text){
    dialog.innerHTML=`<form method="dialog"><h2>${e(title)}</h2><p>${e(text)}</p><button class="filled">Fermer</button></form>`;
    dialog.showModal();
  }
  let deadline = 0;
  let ticking;
  function startTimer(){
    clearInterval(ticking);
    deadline=Date.now()+300000;
    const tick=()=>{const seconds=Math.max(0,Math.ceil((deadline-Date.now())/1000));tell(seconds?`Minuteur : ${String(Math.floor(seconds/60)).padStart(2,'0')}:${String(seconds%60).padStart(2,'0')}`:'Minuteur terminé.');if(!seconds)clearInterval(ticking);};
    ticking=setInterval(tick,250);tick();
  }
  document.addEventListener('change',event=>{
    const checkbox=event.target.closest('[data-shop-item]');
    if(checkbox)A.mutate(data=>{const item=data.shopping.find(row=>row.id===checkbox.dataset.shopItem);if(item)item.done=checkbox.checked;});
  });
  document.addEventListener('submit',event=>{
    if(!['settings-form','recall-form','companion-form'].includes(event.target.id))return;
    event.preventDefault();
    const values=Object.fromEntries(new FormData(event.target));
    if(event.target.id==='settings-form'){
      A.mutate(data=>Object.assign(data.preferences,{dateAlerts:!!values.dateAlerts,official:!!values.official,days:Number(values.days),hour:values.hour}));
      tell('Réglages enregistrés.');checkDateNotices();
    }
    if(event.target.id==='recall-form')fetchRecalls(values.gtin);
    if(event.target.id==='companion-form'){
      const topic=values.question.toLocaleLowerCase('fr');
      tell(topic.includes('budget')?'Voici le budget du foyer.':'Voici deux idées tirées du stock de démonstration.');
      document.getElementById('companion-results').innerHTML=topic.includes('budget')?link('Voir mon budget','budget','outline'):rows(Object.entries(recipes).map(([id,recipe])=>row(recipe.name,recipeAvailability(id),'cook',{params:{recipe:id},visual:thumb(recipe.photo)})));
    }
  });

  globalThis.alimoUI={root,url,active,query,link,btn,title,section,photo,thumb,mark,note,rows,row,label,field,select,frame,feedback,tell,formDialog,editLot,showInfo,normalizeLot,lotFields,closeDialog:()=>dialog.close()};
})();
