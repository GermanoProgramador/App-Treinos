import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';

import 'firebase_options.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  runApp(const MeuApp());
}

class MeuApp extends StatelessWidget {
  const MeuApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'App Treinos',
      theme: ThemeData(primarySwatch: Colors.blue),
      home: const LoginPage(),
    );
  }
}


Future<XFile?> escolherImagem(BuildContext context) async {
  final origem = await showModalBottomSheet<ImageSource>(
    context: context,
    builder: (context) {
      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt),
              title: const Text('Abrir câmera'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('Escolher da galeria'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
          ],
        ),
      );
    },
  );

  if (origem == null) return null;

  return ImagePicker().pickImage(
    source: origem,
    imageQuality: 80,
    maxWidth: 1200,
  );
}

Future<String> enviarImagemAluno({
  required XFile imagem,
  required String alunoId,
  required String campo,
}) async {
  final bytes = await imagem.readAsBytes();
  final nomeArquivo = '$campo-${DateTime.now().millisecondsSinceEpoch}.jpg';

  final ref = FirebaseStorage.instance
      .ref()
      .child('alunos')
      .child(alunoId)
      .child(nomeArquivo);

  await ref.putData(
    bytes,
    SettableMetadata(contentType: 'image/jpeg'),
  );

  return ref.getDownloadURL();
}

Widget imagemUrlAluno(String titulo, String? url) {
  if (url == null || url.trim().isEmpty) {
    return Text('$titulo: sem foto cadastrada');
  }

  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(titulo, style: const TextStyle(fontWeight: FontWeight.bold)),
      const SizedBox(height: 8),
      ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.network(
          url,
          height: 190,
          width: double.infinity,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) {
            return const Text('Não foi possível carregar a imagem.');
          },
        ),
      ),
    ],
  );
}

Widget previewImagemSelecionada(String titulo, XFile? imagem, String? urlAtual) {
  if (imagem == null) {
    return imagemUrlAluno(titulo, urlAtual);
  }

  return FutureBuilder(
    future: imagem.readAsBytes(),
    builder: (context, snapshot) {
      if (!snapshot.hasData) {
        return const Padding(
          padding: EdgeInsets.all(12),
          child: CircularProgressIndicator(),
        );
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(titulo, style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.memory(
              snapshot.data!,
              height: 190,
              width: double.infinity,
              fit: BoxFit.cover,
            ),
          ),
        ],
      );
    },
  );
}

Widget botaoFoto({
  required String texto,
  required VoidCallback onPressed,
}) {
  return SizedBox(
    width: double.infinity,
    height: 48,
    child: OutlinedButton.icon(
      onPressed: onPressed,
      icon: const Icon(Icons.add_a_photo),
      label: Text(texto),
    ),
  );
}


class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final emailController = TextEditingController();
  final senhaController = TextEditingController();
  bool carregando = false;

  Future<void> login() async {
    final email = emailController.text.trim();
    final senha = senhaController.text.trim();

    if (email.isEmpty || senha.isEmpty) {
      mensagem(context, 'Digite e-mail e senha.');
      return;
    }

    setState(() => carregando = true);

    try {
      final credencial = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email,
        password: senha,
      );

      final uid = credencial.user!.uid;
      final doc = await FirebaseFirestore.instance.collection('usuarios').doc(uid).get();

      if (!doc.exists) {
        mensagem(context, 'Usuário não encontrado no banco.');
        return;
      }

      final tipo = doc.data()!['tipo'];

      if (!mounted) return;

      if (tipo == 'professor') {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const ProfessorPage()),
        );
      } else {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => AlunoPage(alunoId: uid)),
        );
      }
    } on FirebaseAuthException catch (e) {
      mensagem(context, tratarErroFirebase(e.code));
    } catch (e) {
      mensagem(context, 'Erro ao entrar: $e');
    } finally {
      if (mounted) setState(() => carregando = false);
    }
  }

  Future<void> criarProfessorTeste() async {
    setState(() => carregando = true);

    try {
      final credencial = await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: 'professor@teste.com',
        password: '123456',
      );

      await FirebaseFirestore.instance.collection('usuarios').doc(credencial.user!.uid).set({
        'nome': 'Professor',
        'email': 'professor@teste.com',
        'tipo': 'professor',
        'criadoEm': FieldValue.serverTimestamp(),
      });

      mensagem(context, 'Professor criado! Login: professor@teste.com / 123456');
    } on FirebaseAuthException catch (e) {
      if (e.code == 'email-already-in-use') {
        mensagem(context, 'Professor já existe. Use professor@teste.com / 123456');
      } else {
        mensagem(context, tratarErroFirebase(e.code));
      }
    } finally {
      if (mounted) setState(() => carregando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.blueGrey[900],
      body: Center(
        child: Container(
          width: 360,
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.fitness_center, size: 80, color: Colors.blue),
              const SizedBox(height: 20),
              const Text(
                'App Treinos',
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 25),
              campoTextoController('E-mail', emailController),
              const SizedBox(height: 15),
              campoTextoController('Senha', senhaController, senha: true),
              const SizedBox(height: 25),
              carregando
                  ? const CircularProgressIndicator()
                  : Column(
                      children: [
                        botaoPrincipal('Entrar', login),
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: criarProfessorTeste,
                          child: const Text('Criar Professor de Teste'),
                        ),
                      ],
                    ),
            ],
          ),
        ),
      ),
    );
  }
}


class DashboardProfessorPage extends StatelessWidget {
  const DashboardProfessorPage({super.key});

  Stream<int> contar(String colecao, {String? campo, String? valor}) {
    Query<Map<String, dynamic>> consulta = FirebaseFirestore.instance.collection(colecao);
    if (campo != null && valor != null) {
      consulta = consulta.where(campo, isEqualTo: valor);
    }

    return consulta.snapshots().map((snapshot) => snapshot.docs.length);
  }

  Widget cardResumo(String titulo, Stream<int> stream, IconData icone, Color cor) {
    return StreamBuilder<int>(
      stream: stream,
      builder: (context, snapshot) {
        final valor = snapshot.data ?? 0;

        return Card(
          elevation: 3,
          child: ListTile(
            leading: Icon(icone, color: cor, size: 36),
            title: Text(titulo),
            subtitle: Text(
              '$valor',
              style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Dashboard do Professor'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          cardResumo(
            'Alunos cadastrados',
            contar('usuarios', campo: 'tipo', valor: 'aluno'),
            Icons.people,
            Colors.indigo,
          ),
          const SizedBox(height: 12),
          cardResumo(
            'Treinos cadastrados',
            contar('treinos'),
            Icons.fitness_center,
            Colors.orange,
          ),
          const SizedBox(height: 12),
          cardResumo(
            'Treinos respondidos',
            contar('treinos', campo: 'status', valor: 'Feito'),
            Icons.check_circle,
            Colors.green,
          ),
        ],
      ),
    );
  }
}

class DetalhesAlunoPage extends StatefulWidget {
  const DetalhesAlunoPage({
    super.key,
    required this.alunoId,
    required this.aluno,
  });

  final String alunoId;
  final Map<String, dynamic> aluno;

  @override
  State<DetalhesAlunoPage> createState() => _DetalhesAlunoPageState();
}

class _DetalhesAlunoPageState extends State<DetalhesAlunoPage> {
  final avaliacaoController = TextEditingController();

  Future<void> salvarAvaliacao() async {
    final texto = avaliacaoController.text.trim();

    if (texto.isEmpty) {
      mensagem(context, 'Digite a avaliação física.');
      return;
    }

    await FirebaseFirestore.instance
        .collection('usuarios')
        .doc(widget.alunoId)
        .collection('avaliacoes')
        .add({
      'texto': texto,
      'criadoEm': FieldValue.serverTimestamp(),
    });

    avaliacaoController.clear();

    if (!mounted) return;
    mensagem(context, 'Avaliação salva.');
  }

  Widget textoInfo(String titulo, dynamic valor) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text('$titulo: ${valor ?? ''}'),
    );
  }

  Widget imagemAluno(String titulo, String? url) {
    if (url == null || url.trim().isEmpty) {
      return Text('$titulo: sem foto cadastrada');
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(titulo, style: const TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Image.network(
          url,
          height: 180,
          width: double.infinity,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) {
            return const Text('Não foi possível carregar a imagem.');
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final aluno = widget.aluno;

    return Scaffold(
      appBar: AppBar(
        title: Text(aluno['nome'] ?? 'Aluno'),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit),
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => EditarAlunoPage(
                    alunoId: widget.alunoId,
                    aluno: aluno,
                  ),
                ),
              );
              if (mounted) setState(() {});
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          textoInfo('Nome', aluno['nome']),
          textoInfo('E-mail', aluno['email']),
          textoInfo('Telefone', aluno['telefone']),
          textoInfo('Objetivo', aluno['objetivo']),
          textoInfo('Idade', aluno['idade']),
          textoInfo('Peso', aluno['peso']),
          textoInfo('Altura', aluno['altura']),
          const SizedBox(height: 20),
          botaoPrincipal('Acompanhar Evolução', () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => EvolucaoAlunoPage(
                  alunoId: widget.alunoId,
                  alunoNome: aluno['nome'] ?? 'Aluno',
                ),
              ),
            );
          }),
          const SizedBox(height: 20),
          imagemAluno('Foto antes', aluno['fotoAntes']),
          const SizedBox(height: 20),
          imagemAluno('Foto depois', aluno['fotoDepois']),
          const SizedBox(height: 25),
          const Text(
            'Nova avaliação física',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          campoTextoController('Ex: peso, medidas, observações...', avaliacaoController),
          const SizedBox(height: 10),
          botaoPrincipal('Salvar Avaliação', salvarAvaliacao),
          const SizedBox(height: 25),
          const Text(
            'Histórico de avaliações',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance
                .collection('usuarios')
                .doc(widget.alunoId)
                .collection('avaliacoes')
                .orderBy('criadoEm', descending: true)
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.hasError) return Text('Erro: ${snapshot.error}');
              if (!snapshot.hasData) return const Padding(
                padding: EdgeInsets.all(16),
                child: CircularProgressIndicator(),
              );

              final avaliacoes = snapshot.data!.docs;

              if (avaliacoes.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Text('Nenhuma avaliação cadastrada.'),
                );
              }

              return Column(
                children: avaliacoes.map((doc) {
                  final avaliacao = doc.data() as Map<String, dynamic>;
                  return Card(
                    child: ListTile(
                      leading: const Icon(Icons.assignment),
                      title: Text(avaliacao['texto'] ?? ''),
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }
}



class EvolucaoAlunoPage extends StatelessWidget {
  const EvolucaoAlunoPage({
    super.key,
    required this.alunoId,
    required this.alunoNome,
  });

  final String alunoId;
  final String alunoNome;

  String listaTexto(dynamic valor) {
    if (valor is List) {
      return valor.where((e) => e.toString().trim().isNotEmpty).join('\n');
    }

    return '';
  }

  int contarRespondidos(List<QueryDocumentSnapshot> treinos) {
    return treinos.where((doc) {
      final treino = doc.data() as Map<String, dynamic>;
      final status = treino['status'] ?? 'Pendente';
      final resposta = treino['resposta'] ?? '';
      return status != 'Pendente' || resposta.toString().trim().isNotEmpty;
    }).length;
  }

  Widget cardResumo(String titulo, String valor, IconData icone) {
    return Card(
      child: ListTile(
        leading: Icon(icone, size: 34),
        title: Text(titulo),
        subtitle: Text(
          valor,
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }

  Widget cardTreino(Map<String, dynamic> treino) {
    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      child: ExpansionTile(
        leading: const Icon(Icons.fitness_center),
        title: Text(treino['titulo'] ?? ''),
        subtitle: Text(
          'Data: ${treino['data'] ?? ''}\n'
          'Status: ${treino['status'] ?? 'Pendente'}',
        ),
        childrenPadding: const EdgeInsets.all(16),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Aquecimento',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          Text(listaTexto(treino['aquecimento']).isEmpty
              ? 'Sem aquecimento cadastrado.'
              : listaTexto(treino['aquecimento'])),
          const SizedBox(height: 12),
          const Text(
            'Treino Principal',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          Text(listaTexto(treino['treinoPrincipal']).isEmpty
              ? 'Sem treino principal cadastrado.'
              : listaTexto(treino['treinoPrincipal'])),
          const SizedBox(height: 12),
          const Text(
            'Desaquecimento',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          Text(listaTexto(treino['desaquecimento']).isEmpty
              ? 'Sem desaquecimento cadastrado.'
              : listaTexto(treino['desaquecimento'])),
          const Divider(height: 28),
          Text('Resposta do aluno: ${treino['resposta'] ?? ''}'),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Evolução - $alunoNome'),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('treinos')
            .where('alunoIds', arrayContains: alunoId)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Erro: ${snapshot.error}'));
          }

          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final treinos = snapshot.data!.docs;
          final total = treinos.length;
          final respondidos = contarRespondidos(treinos);
          final pendentes = total - respondidos;

          if (treinos.isEmpty) {
            return const Center(
              child: Text('Nenhum treino atribuído para este aluno.'),
            );
          }

          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              cardResumo('Total de treinos', '$total', Icons.list_alt),
              cardResumo('Treinos respondidos', '$respondidos', Icons.check_circle),
              cardResumo('Treinos pendentes', '$pendentes', Icons.pending_actions),
              const SizedBox(height: 18),
              const Text(
                'Histórico de Treinos',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              ...treinos.map((doc) {
                final treino = doc.data() as Map<String, dynamic>;
                return cardTreino(treino);
              }),
            ],
          );
        },
      ),
    );
  }
}


class EditarAlunoPage extends StatefulWidget {
  const EditarAlunoPage({
    super.key,
    required this.alunoId,
    required this.aluno,
  });

  final String alunoId;
  final Map<String, dynamic> aluno;

  @override
  State<EditarAlunoPage> createState() => _EditarAlunoPageState();
}

class _EditarAlunoPageState extends State<EditarAlunoPage> {
  late TextEditingController nomeController;
  late TextEditingController emailController;
  late TextEditingController telefoneController;
  late TextEditingController objetivoController;
  late TextEditingController idadeController;
  late TextEditingController pesoController;
  late TextEditingController alturaController;
  late String fotoAntesUrl;
  late String fotoDepoisUrl;
  XFile? fotoAntesSelecionada;
  XFile? fotoDepoisSelecionada;

  bool carregando = false;

  @override
  void initState() {
    super.initState();

    nomeController = TextEditingController(text: widget.aluno['nome'] ?? '');
    emailController = TextEditingController(text: widget.aluno['email'] ?? '');
    telefoneController = TextEditingController(text: widget.aluno['telefone'] ?? '');
    objetivoController = TextEditingController(text: widget.aluno['objetivo'] ?? '');
    idadeController = TextEditingController(text: widget.aluno['idade'] ?? '');
    pesoController = TextEditingController(text: widget.aluno['peso'] ?? '');
    alturaController = TextEditingController(text: widget.aluno['altura'] ?? '');
    fotoAntesUrl = widget.aluno['fotoAntes'] ?? '';
    fotoDepoisUrl = widget.aluno['fotoDepois'] ?? '';
  }

  Future<void> salvarAlteracoes() async {
    final nome = nomeController.text.trim();

    if (nome.isEmpty) {
      mensagem(context, 'Digite o nome do aluno.');
      return;
    }

    setState(() => carregando = true);

    try {
      if (fotoAntesSelecionada != null) {
        fotoAntesUrl = await enviarImagemAluno(
          imagem: fotoAntesSelecionada!,
          alunoId: widget.alunoId,
          campo: 'fotoAntes',
        );
      }

      if (fotoDepoisSelecionada != null) {
        fotoDepoisUrl = await enviarImagemAluno(
          imagem: fotoDepoisSelecionada!,
          alunoId: widget.alunoId,
          campo: 'fotoDepois',
        );
      }

      await FirebaseFirestore.instance.collection('usuarios').doc(widget.alunoId).update({
        'nome': nome,
        'email': emailController.text.trim(),
        'telefone': telefoneController.text.trim(),
        'objetivo': objetivoController.text.trim(),
        'idade': idadeController.text.trim(),
        'peso': pesoController.text.trim(),
        'altura': alturaController.text.trim(),
        'fotoAntes': fotoAntesUrl,
        'fotoDepois': fotoDepoisUrl,
        'atualizadoEm': FieldValue.serverTimestamp(),
      });

      if (!mounted) return;
      mensagem(context, 'Aluno atualizado com sucesso!');
      Navigator.pop(context);
      Navigator.pop(context);
    } catch (e) {
      mensagem(context, 'Erro ao atualizar aluno: $e');
    } finally {
      if (mounted) setState(() => carregando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Editar Aluno'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            campoTextoController('Nome do aluno', nomeController),
            const SizedBox(height: 15),
            campoTextoController('E-mail do aluno', emailController),
            const SizedBox(height: 15),
            campoTextoController('Telefone', telefoneController),
            const SizedBox(height: 15),
            campoTextoController('Objetivo do aluno', objetivoController),
            const SizedBox(height: 15),
            campoTextoController('Idade', idadeController),
            const SizedBox(height: 15),
            campoTextoController('Peso', pesoController),
            const SizedBox(height: 15),
            campoTextoController('Altura', alturaController),
            const SizedBox(height: 15),
            previewImagemSelecionada('Foto antes', fotoAntesSelecionada, null),
            const SizedBox(height: 10),
            botaoFoto(
              texto: 'Adicionar foto antes',
              onPressed: () async {
                final imagem = await escolherImagem(context);
                if (imagem != null) {
                  setState(() => fotoAntesSelecionada = imagem);
                }
              },
            ),
            const SizedBox(height: 20),
            previewImagemSelecionada('Foto depois', fotoDepoisSelecionada, null),
            const SizedBox(height: 10),
            botaoFoto(
              texto: 'Adicionar foto depois',
              onPressed: () async {
                final imagem = await escolherImagem(context);
                if (imagem != null) {
                  setState(() => fotoDepoisSelecionada = imagem);
                }
              },
            ),
            const SizedBox(height: 25),
            carregando
                ? const CircularProgressIndicator()
                : botaoPrincipal('Salvar Alterações', salvarAlteracoes),
          ],
        ),
      ),
    );
  }
}


class HistoricoAlunoPage extends StatelessWidget {
  const HistoricoAlunoPage({super.key, required this.alunoId});

  final String alunoId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Histórico de Treinos'),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('treinos')
            .where('alunoIds', arrayContains: alunoId)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) return Center(child: Text('Erro: ${snapshot.error}'));
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());

          final treinos = snapshot.data!.docs;

          if (treinos.isEmpty) {
            return const Center(child: Text('Nenhum treino no histórico.'));
          }

          return ListView.builder(
            padding: const EdgeInsets.all(20),
            itemCount: treinos.length,
            itemBuilder: (context, index) {
              final treino = treinos[index].data() as Map<String, dynamic>;

              return Card(
                child: ListTile(
                  leading: const Icon(Icons.history),
                  title: Text(treino['titulo'] ?? ''),
                  subtitle: Text(
                    'Data: ${treino['data'] ?? ''}\n'
                    'Status: ${treino['status'] ?? ''}\n'
                    'Resposta: ${treino['resposta'] ?? ''}',
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}


class ProfessorPage extends StatelessWidget {
  const ProfessorPage({super.key});

  Future<void> sair(BuildContext context) async {
    await FirebaseAuth.instance.signOut();
    if (!context.mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const LoginPage()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Painel do Professor'),
        actions: [
          IconButton(
            onPressed: () => sair(context),
            icon: const Icon(Icons.logout),
          )
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            cardMenuClique(
              context,
              'Dashboard',
              Icons.dashboard,
              Colors.purple,
              const DashboardProfessorPage(),
            ),
            const SizedBox(height: 15),
            cardMenuClique(
              context,
              'Cadastrar Aluno',
              Icons.person_add,
              Colors.blue,
              const CadastroAlunoPage(),
            ),
            const SizedBox(height: 15),
            cardMenuClique(
              context,
              'Listar Alunos',
              Icons.people,
              Colors.indigo,
              const ListaAlunosPage(),
            ),
            const SizedBox(height: 15),
            cardMenuClique(
              context,
              'Criar Treino',
              Icons.fitness_center,
              Colors.orange,
              const CriarTreinoPage(),
            ),
            const SizedBox(height: 15),
            cardMenuClique(
              context,
              'Listar Treinos e Respostas',
              Icons.list_alt,
              Colors.green,
              const ListaTreinosProfessorPage(),
            ),
          ],
        ),
      ),
    );
  }
}

class CadastroAlunoPage extends StatefulWidget {
  const CadastroAlunoPage({super.key});

  @override
  State<CadastroAlunoPage> createState() => _CadastroAlunoPageState();
}

class _CadastroAlunoPageState extends State<CadastroAlunoPage> {
  final nomeController = TextEditingController();
  final emailController = TextEditingController();
  final senhaController = TextEditingController();
  final telefoneController = TextEditingController();
  final objetivoController = TextEditingController();
  final idadeController = TextEditingController();
  final pesoController = TextEditingController();
  final alturaController = TextEditingController();
  XFile? fotoAntesSelecionada;
  XFile? fotoDepoisSelecionada;
  bool carregando = false;

  Future<void> salvarAluno() async {
    final nome = nomeController.text.trim();
    final email = emailController.text.trim();
    final senha = senhaController.text.trim();

    if (nome.isEmpty || email.isEmpty || senha.isEmpty) {
      mensagem(context, 'Preencha nome, e-mail e senha.');
      return;
    }

    if (senha.length < 6) {
      mensagem(context, 'A senha precisa ter pelo menos 6 caracteres.');
      return;
    }

    setState(() => carregando = true);

    try {
      final appAluno = await Firebase.initializeApp(
        name: 'CadastroAluno${DateTime.now().millisecondsSinceEpoch}',
        options: DefaultFirebaseOptions.currentPlatform,
      );

      final authAluno = FirebaseAuth.instanceFor(app: appAluno);

      final credencialAluno = await authAluno.createUserWithEmailAndPassword(
        email: email,
        password: senha,
      );

      final alunoId = credencialAluno.user!.uid;

      String fotoAntesUrl = '';
      String fotoDepoisUrl = '';

      if (fotoAntesSelecionada != null) {
        fotoAntesUrl = await enviarImagemAluno(
          imagem: fotoAntesSelecionada!,
          alunoId: alunoId,
          campo: 'fotoAntes',
        );
      }

      if (fotoDepoisSelecionada != null) {
        fotoDepoisUrl = await enviarImagemAluno(
          imagem: fotoDepoisSelecionada!,
          alunoId: alunoId,
          campo: 'fotoDepois',
        );
      }

      await FirebaseFirestore.instance.collection('usuarios').doc(alunoId).set({
        'nome': nome,
        'email': email,
        'telefone': telefoneController.text.trim(),
        'objetivo': objetivoController.text.trim(),
        'idade': idadeController.text.trim(),
        'peso': pesoController.text.trim(),
        'altura': alturaController.text.trim(),
        'fotoAntes': fotoAntesUrl,
        'fotoDepois': fotoDepoisUrl,
        'tipo': 'aluno',
        'criadoEm': FieldValue.serverTimestamp(),
      });

      await authAluno.signOut();
      await appAluno.delete();

      if (!mounted) return;
      mensagem(context, 'Aluno cadastrado com sucesso!');
      Navigator.pop(context);
    } on FirebaseAuthException catch (e) {
      mensagem(context, tratarErroFirebase(e.code));
    } catch (e) {
      mensagem(context, 'Erro ao salvar aluno: $e');
    } finally {
      if (mounted) setState(() => carregando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Cadastrar Aluno')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            campoTextoController('Nome do aluno', nomeController),
            const SizedBox(height: 15),
            campoTextoController('E-mail do aluno', emailController),
            const SizedBox(height: 15),
            campoTextoController('Senha do aluno', senhaController, senha: true),
            const SizedBox(height: 15),
            campoTextoController('Telefone', telefoneController),
            const SizedBox(height: 15),
            campoTextoController('Objetivo do aluno', objetivoController),
            const SizedBox(height: 15),
            campoTextoController('Idade', idadeController),
            const SizedBox(height: 15),
            campoTextoController('Peso', pesoController),
            const SizedBox(height: 15),
            campoTextoController('Altura', alturaController),
            const SizedBox(height: 15),
            previewImagemSelecionada('Foto antes', fotoAntesSelecionada, null),
            const SizedBox(height: 10),
            botaoFoto(
              texto: 'Alterar foto antes',
              onPressed: () async {
                final imagem = await escolherImagem(context);
                if (imagem != null) {
                  setState(() => fotoAntesSelecionada = imagem);
                }
              },
            ),
            const SizedBox(height: 20),
            previewImagemSelecionada('Foto depois', fotoDepoisSelecionada, null),
            const SizedBox(height: 10),
            botaoFoto(
              texto: 'Alterar foto depois',
              onPressed: () async {
                final imagem = await escolherImagem(context);
                if (imagem != null) {
                  setState(() => fotoDepoisSelecionada = imagem);
                }
              },
            ),
            const SizedBox(height: 25),
            carregando ? const CircularProgressIndicator() : botaoPrincipal('Salvar Aluno', salvarAluno),
          ],
        ),
      ),
    );
  }
}

class ListaAlunosPage extends StatelessWidget {
  const ListaAlunosPage({super.key});

  Future<void> excluirAluno(BuildContext context, String id) async {
    await FirebaseFirestore.instance.collection('usuarios').doc(id).delete();
    if (!context.mounted) return;
    mensagem(context, 'Aluno removido da lista.');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Lista de Alunos')),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('usuarios')
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) return Center(child: Text('Erro: ${snapshot.error}'));
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());

          final alunos = snapshot.data!.docs.where((doc) {
            final dados = doc.data() as Map<String, dynamic>;
            return dados['tipo'] == 'aluno';
          }).toList();

          if (alunos.isEmpty) return const Center(child: Text('Nenhum aluno cadastrado.'));

          return ListView.builder(
            padding: const EdgeInsets.all(20),
            itemCount: alunos.length,
            itemBuilder: (context, index) {
              final doc = alunos[index];
              final aluno = doc.data() as Map<String, dynamic>;

              return Card(
                child: ListTile(
                  leading: const Icon(Icons.person),
                  title: Text(aluno['nome'] ?? ''),
                  subtitle: Text(
                    'E-mail: ${aluno['email'] ?? ''}\n'
                    'Telefone: ${aluno['telefone'] ?? ''}\n'
                    'Objetivo: ${aluno['objetivo'] ?? ''}\n'
                    'Idade: ${aluno['idade'] ?? ''}\n'
                    'Peso: ${aluno['peso'] ?? ''}\n'
                    'Altura: ${aluno['altura'] ?? ''}',
                  ),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => DetalhesAlunoPage(alunoId: doc.id, aluno: aluno),
                      ),
                    );
                  },
                  trailing: IconButton(
                    icon: const Icon(Icons.delete, color: Colors.red),
                    onPressed: () => excluirAluno(context, doc.id),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}


class CriarTreinoPage extends StatefulWidget {
  const CriarTreinoPage({super.key});

  @override
  State<CriarTreinoPage> createState() => _CriarTreinoPageState();
}

class _CriarTreinoPageState extends State<CriarTreinoPage> {
  final tituloController = TextEditingController();
  final dataController = TextEditingController();

  final List<TextEditingController> aquecimentoControllers = [
    TextEditingController(),
  ];
  final List<TextEditingController> treinoPrincipalControllers = [
    TextEditingController(),
  ];
  final List<TextEditingController> desaquecimentoControllers = [
    TextEditingController(),
  ];

  final Set<String> alunosSelecionadosIds = {};
  final Map<String, String> alunosSelecionadosNomes = {};

  bool carregando = false;

  List<String> textosValidos(List<TextEditingController> controllers) {
    return controllers
        .map((c) => c.text.trim())
        .where((texto) => texto.isNotEmpty)
        .toList();
  }

  Widget blocoTreino({
    required String titulo,
    required IconData icone,
    required List<TextEditingController> controllers,
    required VoidCallback adicionarLinha,
  }) {
    return Card(
      elevation: 2,
      margin: const EdgeInsets.only(bottom: 18),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icone),
                const SizedBox(width: 8),
                Text(
                  titulo,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                IconButton(
                  onPressed: adicionarLinha,
                  icon: const Icon(Icons.add_circle, color: Colors.green),
                  tooltip: 'Adicionar linha',
                ),
              ],
            ),
            const SizedBox(height: 8),
            ...List.generate(controllers.length, (index) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    Expanded(
                      child: campoTextoController(
                        '${index + 1}. Exercício / orientação',
                        controllers[index],
                      ),
                    ),
                    if (controllers.length > 1)
                      IconButton(
                        onPressed: () {
                          setState(() {
                            controllers[index].dispose();
                            controllers.removeAt(index);
                          });
                        },
                        icon: const Icon(Icons.remove_circle, color: Colors.red),
                      ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  Future<void> salvarTreino() async {
    final titulo = tituloController.text.trim();

    final aquecimento = textosValidos(aquecimentoControllers);
    final treinoPrincipal = textosValidos(treinoPrincipalControllers);
    final desaquecimento = textosValidos(desaquecimentoControllers);

    if (titulo.isEmpty) {
      mensagem(context, 'Digite o título do treino.');
      return;
    }

    if (aquecimento.isEmpty && treinoPrincipal.isEmpty && desaquecimento.isEmpty) {
      mensagem(context, 'Adicione pelo menos uma linha no treino.');
      return;
    }

    setState(() => carregando = true);

    try {
      await FirebaseFirestore.instance.collection('treinos').add({
        'titulo': titulo,
        'data': dataController.text.trim(),
        'aquecimento': aquecimento,
        'treinoPrincipal': treinoPrincipal,
        'desaquecimento': desaquecimento,
        'alunoIds': alunosSelecionadosIds.toList(),
        'alunoNomes': alunosSelecionadosNomes.values.toList(),
        'semAluno': alunosSelecionadosIds.isEmpty,
        'status': 'Pendente',
        'resposta': '',
        'criadoEm': FieldValue.serverTimestamp(),
      });

      if (!mounted) return;

      if (alunosSelecionadosIds.isEmpty) {
        mensagem(context, 'Treino modelo salvo na nuvem!');
      } else {
        mensagem(context, 'Treino enviado para ${alunosSelecionadosIds.length} aluno(s)!');
      }

      Navigator.pop(context);
    } catch (e) {
      mensagem(context, 'Erro ao salvar treino: $e');
    } finally {
      if (mounted) setState(() => carregando = false);
    }
  }

  Widget listaAlunosParaSelecionar() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance.collection('usuarios').snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Text('Erro ao carregar alunos: ${snapshot.error}');
        }

        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.all(12),
            child: CircularProgressIndicator(),
          );
        }

        final docs = snapshot.data!.docs.where((doc) {
          final dados = doc.data() as Map<String, dynamic>;
          return dados['tipo'] == 'aluno';
        }).toList();

        if (docs.isEmpty) {
          return const Text(
            'Nenhum aluno cadastrado. O treino será salvo como modelo na nuvem.',
            style: TextStyle(color: Colors.orange),
          );
        }

        return Card(
          elevation: 2,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Enviar para alunos',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Não selecione ninguém se quiser deixar apenas como modelo na nuvem.',
                ),
                const SizedBox(height: 8),
                ...docs.map((doc) {
                  final aluno = doc.data() as Map<String, dynamic>;
                  final nome = aluno['nome'] ?? '';
                  final selecionado = alunosSelecionadosIds.contains(doc.id);

                  return CheckboxListTile(
                    value: selecionado,
                    title: Text(nome),
                    subtitle: Text(aluno['email'] ?? ''),
                    onChanged: (valor) {
                      setState(() {
                        if (valor == true) {
                          alunosSelecionadosIds.add(doc.id);
                          alunosSelecionadosNomes[doc.id] = nome;
                        } else {
                          alunosSelecionadosIds.remove(doc.id);
                          alunosSelecionadosNomes.remove(doc.id);
                        }
                      });
                    },
                  );
                }),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  void dispose() {
    tituloController.dispose();
    dataController.dispose();

    for (final c in aquecimentoControllers) {
      c.dispose();
    }
    for (final c in treinoPrincipalControllers) {
      c.dispose();
    }
    for (final c in desaquecimentoControllers) {
      c.dispose();
    }

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Criar Treino')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            campoTextoController('Título do treino', tituloController),
            const SizedBox(height: 15),
            campoTextoController('Data do treino', dataController),
            const SizedBox(height: 20),
            blocoTreino(
              titulo: 'Aquecimento',
              icone: Icons.local_fire_department,
              controllers: aquecimentoControllers,
              adicionarLinha: () {
                setState(() {
                  aquecimentoControllers.add(TextEditingController());
                });
              },
            ),
            blocoTreino(
              titulo: 'Treino Principal',
              icone: Icons.fitness_center,
              controllers: treinoPrincipalControllers,
              adicionarLinha: () {
                setState(() {
                  treinoPrincipalControllers.add(TextEditingController());
                });
              },
            ),
            blocoTreino(
              titulo: 'Desaquecimento',
              icone: Icons.self_improvement,
              controllers: desaquecimentoControllers,
              adicionarLinha: () {
                setState(() {
                  desaquecimentoControllers.add(TextEditingController());
                });
              },
            ),
            listaAlunosParaSelecionar(),
            const SizedBox(height: 25),
            carregando
                ? const CircularProgressIndicator()
                : botaoPrincipal('Salvar Treino', salvarTreino),
          ],
        ),
      ),
    );
  }
}


class ListaTreinosProfessorPage extends StatelessWidget {
  const ListaTreinosProfessorPage({super.key});

  Future<void> excluirTreino(BuildContext context, String id) async {
    await FirebaseFirestore.instance.collection('treinos').doc(id).delete();
    if (!context.mounted) return;
    mensagem(context, 'Treino excluído.');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Treinos e Respostas')),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('treinos')
            .orderBy('criadoEm', descending: true)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) return Center(child: Text('Erro: ${snapshot.error}'));
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());

          final treinos = snapshot.data!.docs;

          if (treinos.isEmpty) return const Center(child: Text('Nenhum treino cadastrado.'));

          return ListView.builder(
            padding: const EdgeInsets.all(20),
            itemCount: treinos.length,
            itemBuilder: (context, index) {
              final doc = treinos[index];
              final treino = doc.data() as Map<String, dynamic>;

              return Card(
                child: ListTile(
                  leading: const Icon(Icons.fitness_center),
                  title: Text(treino['titulo'] ?? ''),
                  subtitle: Text(
                    'Aluno(s): ${((treino['alunoNomes'] as List?)?.join(', ') ?? (treino['semAluno'] == true ? 'Modelo na nuvem' : ''))}\n'
                    'Data: ${treino['data'] ?? ''}\n'
                    'Aquecimento: ${((treino['aquecimento'] as List?)?.join(' | ') ?? '')}\n'
                    'Treino Principal: ${((treino['treinoPrincipal'] as List?)?.join(' | ') ?? '')}\n'
                    'Desaquecimento: ${((treino['desaquecimento'] as List?)?.join(' | ') ?? '')}\n'
                    'Status: ${treino['status'] ?? ''}\n'
                    'Resposta: ${treino['resposta'] ?? ''}',
                  ),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => EditarTreinoPage(
                          treinoId: doc.id,
                          treino: treino,
                        ),
                      ),
                    );
                  },
                  trailing: IconButton(
                    icon: const Icon(Icons.delete, color: Colors.red),
                    onPressed: () => excluirTreino(context, doc.id),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}


class EditarTreinoPage extends StatefulWidget {
  const EditarTreinoPage({
    super.key,
    required this.treinoId,
    required this.treino,
  });

  final String treinoId;
  final Map<String, dynamic> treino;

  @override
  State<EditarTreinoPage> createState() => _EditarTreinoPageState();
}

class _EditarTreinoPageState extends State<EditarTreinoPage> {
  late TextEditingController tituloController;
  late TextEditingController dataController;

  final List<TextEditingController> aquecimentoControllers = [];
  final List<TextEditingController> treinoPrincipalControllers = [];
  final List<TextEditingController> desaquecimentoControllers = [];

  final Set<String> alunosSelecionadosIds = {};
  final Map<String, String> alunosSelecionadosNomes = {};

  bool carregando = false;

  @override
  void initState() {
    super.initState();

    tituloController = TextEditingController(text: widget.treino['titulo'] ?? '');
    dataController = TextEditingController(text: widget.treino['data'] ?? '');

    carregarLista(widget.treino['aquecimento'], aquecimentoControllers);
    carregarLista(widget.treino['treinoPrincipal'], treinoPrincipalControllers);
    carregarLista(widget.treino['desaquecimento'], desaquecimentoControllers);

    final ids = widget.treino['alunoIds'];
    if (ids is List) {
      alunosSelecionadosIds.addAll(ids.map((e) => e.toString()));
    }

    final nomes = widget.treino['alunoNomes'];
    if (nomes is List) {
      for (int i = 0; i < nomes.length; i++) {
        final id = i < alunosSelecionadosIds.length
            ? alunosSelecionadosIds.elementAt(i)
            : '';
        if (id.isNotEmpty) {
          alunosSelecionadosNomes[id] = nomes[i].toString();
        }
      }
    }
  }

  void carregarLista(dynamic dados, List<TextEditingController> destino) {
    if (dados is List && dados.isNotEmpty) {
      for (final item in dados) {
        destino.add(TextEditingController(text: item.toString()));
      }
    } else {
      destino.add(TextEditingController());
    }
  }

  List<String> textosValidos(List<TextEditingController> controllers) {
    return controllers
        .map((c) => c.text.trim())
        .where((texto) => texto.isNotEmpty)
        .toList();
  }

  Widget blocoTreino({
    required String titulo,
    required IconData icone,
    required List<TextEditingController> controllers,
    required VoidCallback adicionarLinha,
  }) {
    return Card(
      elevation: 2,
      margin: const EdgeInsets.only(bottom: 18),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icone),
                const SizedBox(width: 8),
                Text(
                  titulo,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                IconButton(
                  onPressed: adicionarLinha,
                  icon: const Icon(Icons.add_circle, color: Colors.green),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ...List.generate(controllers.length, (index) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    Expanded(
                      child: campoTextoController(
                        '${index + 1}. Exercício / orientação',
                        controllers[index],
                      ),
                    ),
                    if (controllers.length > 1)
                      IconButton(
                        onPressed: () {
                          setState(() {
                            controllers[index].dispose();
                            controllers.removeAt(index);
                          });
                        },
                        icon: const Icon(Icons.remove_circle, color: Colors.red),
                      ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  Widget listaAlunosParaSelecionar() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance.collection('usuarios').snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Text('Erro ao carregar alunos: ${snapshot.error}');
        }

        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.all(12),
            child: CircularProgressIndicator(),
          );
        }

        final docs = snapshot.data!.docs.where((doc) {
          final dados = doc.data() as Map<String, dynamic>;
          return dados['tipo'] == 'aluno';
        }).toList();

        if (docs.isEmpty) {
          return const Text(
            'Nenhum aluno cadastrado.',
            style: TextStyle(color: Colors.orange),
          );
        }

        return Card(
          elevation: 2,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Alunos deste treino',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Marque um ou mais alunos. Se não marcar ninguém, o treino fica como modelo na nuvem.',
                ),
                const SizedBox(height: 8),
                ...docs.map((doc) {
                  final aluno = doc.data() as Map<String, dynamic>;
                  final nome = aluno['nome'] ?? '';
                  final selecionado = alunosSelecionadosIds.contains(doc.id);

                  return CheckboxListTile(
                    value: selecionado,
                    title: Text(nome),
                    subtitle: Text(aluno['email'] ?? ''),
                    onChanged: (valor) {
                      setState(() {
                        if (valor == true) {
                          alunosSelecionadosIds.add(doc.id);
                          alunosSelecionadosNomes[doc.id] = nome;
                        } else {
                          alunosSelecionadosIds.remove(doc.id);
                          alunosSelecionadosNomes.remove(doc.id);
                        }
                      });
                    },
                  );
                }),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> salvarAlteracoes() async {
    final titulo = tituloController.text.trim();

    final aquecimento = textosValidos(aquecimentoControllers);
    final treinoPrincipal = textosValidos(treinoPrincipalControllers);
    final desaquecimento = textosValidos(desaquecimentoControllers);

    if (titulo.isEmpty) {
      mensagem(context, 'Digite o título do treino.');
      return;
    }

    if (aquecimento.isEmpty && treinoPrincipal.isEmpty && desaquecimento.isEmpty) {
      mensagem(context, 'Adicione pelo menos uma linha no treino.');
      return;
    }

    setState(() => carregando = true);

    try {
      await FirebaseFirestore.instance.collection('treinos').doc(widget.treinoId).update({
        'titulo': titulo,
        'data': dataController.text.trim(),
        'aquecimento': aquecimento,
        'treinoPrincipal': treinoPrincipal,
        'desaquecimento': desaquecimento,
        'alunoIds': alunosSelecionadosIds.toList(),
        'alunoNomes': alunosSelecionadosNomes.values.toList(),
        'semAluno': alunosSelecionadosIds.isEmpty,
        'atualizadoEm': FieldValue.serverTimestamp(),
      });

      if (!mounted) return;
      mensagem(context, 'Treino atualizado com sucesso!');
      Navigator.pop(context);
    } catch (e) {
      mensagem(context, 'Erro ao atualizar treino: $e');
    } finally {
      if (mounted) setState(() => carregando = false);
    }
  }

  @override
  void dispose() {
    tituloController.dispose();
    dataController.dispose();

    for (final c in aquecimentoControllers) {
      c.dispose();
    }
    for (final c in treinoPrincipalControllers) {
      c.dispose();
    }
    for (final c in desaquecimentoControllers) {
      c.dispose();
    }

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Editar Treino'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            campoTextoController('Título do treino', tituloController),
            const SizedBox(height: 15),
            campoTextoController('Data do treino', dataController),
            const SizedBox(height: 20),
            blocoTreino(
              titulo: 'Aquecimento',
              icone: Icons.local_fire_department,
              controllers: aquecimentoControllers,
              adicionarLinha: () {
                setState(() {
                  aquecimentoControllers.add(TextEditingController());
                });
              },
            ),
            blocoTreino(
              titulo: 'Treino Principal',
              icone: Icons.fitness_center,
              controllers: treinoPrincipalControllers,
              adicionarLinha: () {
                setState(() {
                  treinoPrincipalControllers.add(TextEditingController());
                });
              },
            ),
            blocoTreino(
              titulo: 'Desaquecimento',
              icone: Icons.self_improvement,
              controllers: desaquecimentoControllers,
              adicionarLinha: () {
                setState(() {
                  desaquecimentoControllers.add(TextEditingController());
                });
              },
            ),
            listaAlunosParaSelecionar(),
            const SizedBox(height: 25),
            carregando
                ? const CircularProgressIndicator()
                : botaoPrincipal('Salvar Alterações', salvarAlteracoes),
          ],
        ),
      ),
    );
  }
}


class AlunoPage extends StatelessWidget {
  const AlunoPage({super.key, required this.alunoId});

  final String alunoId;

  Future<void> sair(BuildContext context) async {
    await FirebaseAuth.instance.signOut();
    if (!context.mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const LoginPage()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Painel do Aluno'),
        actions: [
          IconButton(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => MeusDadosAlunoPage(alunoId: alunoId)),
              );
            },
            icon: const Icon(Icons.person),
            tooltip: 'Meus dados',
          ),
          IconButton(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => HistoricoAlunoPage(alunoId: alunoId)),
              );
            },
            icon: const Icon(Icons.history),
          ),
          IconButton(
            onPressed: () => sair(context),
            icon: const Icon(Icons.logout),
          )
        ],
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('treinos')
            .where('alunoIds', arrayContains: alunoId)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) return Center(child: Text('Erro: ${snapshot.error}'));
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());

          final treinos = snapshot.data!.docs;

          if (treinos.isEmpty) return const Center(child: Text('Nenhum treino disponível.'));

          return ListView.builder(
            padding: const EdgeInsets.all(20),
            itemCount: treinos.length,
            itemBuilder: (context, index) {
              final doc = treinos[index];
              final treino = doc.data() as Map<String, dynamic>;

              return Card(
                child: ListTile(
                  leading: const Icon(Icons.assignment),
                  title: Text(treino['titulo'] ?? ''),
                  subtitle: Text(
                    'Data: ${treino['data'] ?? ''}\n'
                    'Status: ${treino['status'] ?? ''}',
                  ),
                  trailing: const Icon(Icons.arrow_forward_ios),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ResponderTreinoPage(treinoId: doc.id),
                      ),
                    );
                  },
                ),
              );
            },
          );
        },
      ),
    );
  }
}


class MeusDadosAlunoPage extends StatelessWidget {
  const MeusDadosAlunoPage({super.key, required this.alunoId});

  final String alunoId;

  Widget textoInfo(String titulo, dynamic valor) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        '$titulo: ${valor ?? ''}',
        style: const TextStyle(fontSize: 16),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Meus Dados'),
      ),
      body: FutureBuilder<DocumentSnapshot>(
        future: FirebaseFirestore.instance.collection('usuarios').doc(alunoId).get(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Erro: ${snapshot.error}'));
          }

          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          if (!snapshot.data!.exists) {
            return const Center(child: Text('Dados do aluno não encontrados.'));
          }

          final aluno = snapshot.data!.data() as Map<String, dynamic>;

          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const Icon(Icons.person, size: 80),
              const SizedBox(height: 12),
              Center(
                child: Text(
                  aluno['nome'] ?? 'Aluno',
                  style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(height: 25),
              textoInfo('E-mail', aluno['email']),
              textoInfo('Telefone', aluno['telefone']),
              textoInfo('Objetivo', aluno['objetivo']),
              textoInfo('Idade', aluno['idade']),
              textoInfo('Peso', aluno['peso']),
              textoInfo('Altura', aluno['altura']),
              const SizedBox(height: 20),
              imagemUrlAluno('Foto antes', aluno['fotoAntes']),
              const SizedBox(height: 20),
              imagemUrlAluno('Foto depois', aluno['fotoDepois']),
            ],
          );
        },
      ),
    );
  }
}


class ResponderTreinoPage extends StatefulWidget {
  const ResponderTreinoPage({super.key, required this.treinoId});

  final String treinoId;

  @override
  State<ResponderTreinoPage> createState() => _ResponderTreinoPageState();
}

class _ResponderTreinoPageState extends State<ResponderTreinoPage> {
  final respostaController = TextEditingController();
  String status = 'Feito';
  bool carregando = false;

  Future<void> enviarResposta() async {
    setState(() => carregando = true);

    try {
      await FirebaseFirestore.instance.collection('treinos').doc(widget.treinoId).update({
        'status': status,
        'resposta': respostaController.text.trim(),
        'respondidoEm': FieldValue.serverTimestamp(),
      });

      if (!mounted) return;
      mensagem(context, 'Resposta enviada!');
      Navigator.pop(context);
    } catch (e) {
      mensagem(context, 'Erro ao enviar resposta: $e');
    } finally {
      if (mounted) setState(() => carregando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Responder Treino')),
      body: FutureBuilder<DocumentSnapshot>(
        future: FirebaseFirestore.instance.collection('treinos').doc(widget.treinoId).get(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());

          final treino = snapshot.data!.data() as Map<String, dynamic>;

          return SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  treino['titulo'] ?? '',
                  style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10),
                Text('Data: ${treino['data'] ?? ''}'),
                const SizedBox(height: 10),
                const Text('Aquecimento:', style: TextStyle(fontWeight: FontWeight.bold)),
                Text(((treino['aquecimento'] as List?)?.join('\n') ?? '')),
                const SizedBox(height: 10),
                const Text('Treino Principal:', style: TextStyle(fontWeight: FontWeight.bold)),
                Text(((treino['treinoPrincipal'] as List?)?.join('\n') ?? '')),
                const SizedBox(height: 10),
                const Text('Desaquecimento:', style: TextStyle(fontWeight: FontWeight.bold)),
                Text(((treino['desaquecimento'] as List?)?.join('\n') ?? '')),
                const SizedBox(height: 25),
                DropdownButtonFormField<String>(
                  value: status,
                  decoration: InputDecoration(
                    labelText: 'Status do treino',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'Feito', child: Text('Feito')),
                    DropdownMenuItem(value: 'Não feito', child: Text('Não feito')),
                    DropdownMenuItem(value: 'Parcial', child: Text('Parcial')),
                  ],
                  onChanged: (valor) {
                    setState(() => status = valor!);
                  },
                ),
                const SizedBox(height: 15),
                campoTextoController('Como foi o treino?', respostaController),
                const SizedBox(height: 25),
                carregando ? const CircularProgressIndicator() : botaoPrincipal('Enviar Resposta', enviarResposta),
              ],
            ),
          );
        },
      ),
    );
  }
}

Widget campoTextoController(String texto, TextEditingController controller, {bool senha = false}) {
  return TextField(
    controller: controller,
    obscureText: senha,
    decoration: InputDecoration(
      labelText: texto,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    ),
  );
}

Widget botaoPrincipal(String texto, VoidCallback acao) {
  return SizedBox(
    width: double.infinity,
    height: 50,
    child: ElevatedButton(
      onPressed: acao,
      child: Text(texto),
    ),
  );
}

Widget cardMenu(String titulo, IconData icone, Color cor) {
  return Container(
    width: double.infinity,
    height: 100,
    decoration: BoxDecoration(
      color: cor,
      borderRadius: BorderRadius.circular(18),
    ),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icone, color: Colors.white, size: 40),
        const SizedBox(width: 15),
        Text(
          titulo,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    ),
  );
}

Widget cardMenuClique(
  BuildContext context,
  String titulo,
  IconData icone,
  Color cor,
  Widget pagina,
) {
  return InkWell(
    onTap: () {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => pagina),
      );
    },
    child: cardMenu(titulo, icone, cor),
  );
}

void mensagem(BuildContext context, String texto) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(texto)),
  );
}

String tratarErroFirebase(String codigo) {
  switch (codigo) {
    case 'invalid-email':
      return 'E-mail inválido.';
    case 'user-not-found':
      return 'Usuário não encontrado.';
    case 'wrong-password':
      return 'Senha incorreta.';
    case 'email-already-in-use':
      return 'Este e-mail já está cadastrado.';
    case 'weak-password':
      return 'Senha fraca. Use pelo menos 6 caracteres.';
    case 'invalid-credential':
      return 'E-mail ou senha incorretos.';
    default:
      return 'Erro: $codigo';
  }
}
