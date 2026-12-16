(function(){
 const db=window.supabaseClient;
 let cache=[];
 const esc=s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
 const euro=v=>Number(v||0).toLocaleString('pt-PT',{style:'currency',currency:'EUR'});
 const datePT=v=>v?new Date(v+'T12:00:00').toLocaleDateString('pt-PT'):'—';
 window.carregarPropostas=async function(){
  const box=document.getElementById('propostas-lista'); if(!box)return;
  box.textContent='A carregar propostas...';
  const {data,error}=await db.from('ela_propostas').select('*').eq('status','pendente').gt('expires_at',new Date().toISOString()).order('created_at',{ascending:false});
  if(error){box.innerHTML=`<div class="prop-empty">Não foi possível carregar as propostas: ${esc(error.message)}<br><small>Confirma se executaste o SQL de propostas na Supabase.</small></div>`;return;}
  cache=data||[]; render(cache);
 };
 function render(rows){const box=document.getElementById('propostas-lista'); if(!rows.length){box.innerHTML='<div class="prop-empty">Não existem propostas pendentes. Podes criar uma nova proposta no botão acima.</div>';return;}
 box.innerHTML='<div class="prop-grid">'+rows.map(p=>{let itens=Array.isArray(p.itens)?p.itens:JSON.parse(p.itens||'[]');let lines=itens.map(i=>`<li>${esc(i.subtipo||i.nome||i.tipo||'Item')} (${Number(i.quantidade)||1}x)${i.descricao?`<br><small>${esc(i.descricao)}</small>`:''}</li>`).join('');let exp=Math.max(0,Math.ceil((new Date(p.expires_at)-new Date())/86400000));return `<article class="prop-card" data-name="${esc(p.nome).toLowerCase()}"><div style="display:flex;justify-content:space-between;gap:8px;align-items:start"><h3>${esc(p.nome)}</h3><span class="prop-exp">${exp} dias restantes</span></div><div class="prop-meta">Criada em ${new Date(p.created_at).toLocaleDateString('pt-PT')}<br>${p.telefone?`Tel.: ${esc(p.telefone)}<br>`:''}${p.email?esc(p.email):''}</div><ul class="prop-items">${lines}</ul><div class="prop-total">${euro(p.preco_final??p.preco_total)}</div><div class="prop-card-actions"><button class="prop-btn" onclick="abrirConfirmacaoProposta('${p.id}')">Confirmar proposta</button><button class="prop-btn secondary" onclick="eliminarProposta('${p.id}')">Eliminar</button></div></article>`}).join('')+'</div>'; }
 window.filtrarPropostas=function(){const t=(document.getElementById('pesquisa-propostas').value||'').toLowerCase();render(cache.filter(p=>String(p.nome||'').toLowerCase().includes(t)));};
 window.abrirConfirmacaoProposta=function(id){document.getElementById('proposta-selecionada').value=id;document.getElementById('data-inicio-proposta').value=new Date().toISOString().slice(0,10);document.getElementById('modal-confirmar').style.display='flex';};
 window.fecharModalProposta=function(){document.getElementById('modal-confirmar').style.display='none';};
 window.converterProposta=async function(){
  const id=document.getElementById('proposta-selecionada').value, data=document.getElementById('data-inicio-proposta').value;
  if(!data){alert('Escolhe a data de início.');return;}
  const btn=document.querySelector('#modal-confirmar .prop-btn');btn.disabled=true;btn.textContent='A confirmar...';
  try{
   const {data:p,error}=await db.from('ela_propostas').select('*').eq('id',id).eq('status','pendente').single();if(error)throw error;
   const itens=Array.isArray(p.itens)?p.itens:JSON.parse(p.itens||'[]');
   const inicio=new Date(data+'T12:00:00'); const hoje=new Date(); hoje.setHours(0,0,0,0); if(inicio<hoje)throw new Error('A data de início não pode estar no passado.'); if(inicio.getDay()===0)throw new Error('A data de início não pode ser domingo.');
   const segunda=new Date(inicio);segunda.setDate(segunda.getDate()-((segunda.getDay()+6)%7));
   const livre=await window.semanaTemEspaco(segunda,itens);if(!livre)throw new Error('A semana escolhida não tem disponibilidade para estes itens. Escolhe outra data de início.');
   const dias=itens.reduce((a,i)=>a+(Number(i.dias)||3)*(Number(i.quantidade)||1),0);
   const entrega=window.calcularDataEntrega(inicio,dias);
   const pedido={nome:p.nome,data_pedido:data,data_real:data,itens:JSON.stringify(itens),data_entrega:window.formatarParaISO(entrega),status:'pendente',preco_total:Number(p.preco_total)||0,preco_final:Number(p.preco_final??p.preco_total)||0,cupao_codigo:p.cupao_codigo||null,desconto_percentagem:p.desconto_percentagem||null,valor_adiantado:0,pagamentos:JSON.stringify([]),email_cliente:p.email||null,fatura_contato_envio:p.telefone||null};
   const {data:novo,error:insErr}=await db.from('pedidos').insert(pedido).select('id').single();if(insErr)throw insErr;
   // Só ao confirmar a proposta é que a cliente entra/é atualizada na Central de Clientes.
   const nifFicha = p.nif && p.nif.trim() ? p.nif.trim() : '';
   const {data:cliRpc} = await db.rpc('registar_cliente_financas',{p_nome:p.nome,p_email:p.email||'',p_nif:nifFicha});
   if(p.telefone){if(cliRpc&&cliRpc.id){await db.from('clientes_financas').update({telefone:p.telefone}).eq('id',cliRpc.id);}else{await db.from('clientes_financas').update({telefone:p.telefone}).ilike('nome',p.nome);}}
   const {error:updErr}=await db.from('ela_propostas').update({status:'convertida',pedido_id:novo.id,converted_at:new Date().toISOString()}).eq('id',id).eq('status','pendente');if(updErr){await db.from('pedidos').delete().eq('id',novo.id);throw updErr;}
   alert('Proposta confirmada e convertida em pedido. Já aparece na Lista de Espera.');location.href='lista-espera.html';
  }catch(e){alert(e.message||'Erro ao confirmar proposta.');}finally{btn.disabled=false;btn.textContent='Confirmar e criar pedido';}
 };
 window.eliminarProposta=async function(id){if(!confirm('Eliminar esta proposta? Esta ação não pode ser desfeita.'))return;const {error}=await db.from('ela_propostas').delete().eq('id',id).eq('status','pendente');if(error)alert('Erro ao eliminar: '+error.message);else carregarPropostas();};
 document.addEventListener('DOMContentLoaded',carregarPropostas);
})();
