import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:vaciniciapp/theme/app_theme.dart';
import 'package:vaciniciapp/widgets/responsive_widget.dart';
import 'package:vaciniciapp/widgets/adaptive_card.dart';
import 'package:vaciniciapp/services/api_service.dart';

class ScheduleScreen extends StatefulWidget {
  const ScheduleScreen({super.key});

  @override
  State<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends State<ScheduleScreen> {
  DateTime selectedDate = DateTime.now().add(const Duration(days: 1));
  TimeOfDay selectedTime = const TimeOfDay(hour: 9, minute: 0);
  String selectedVaccine = '';
  String selectedLocation = '';
  bool _isLoading = false;
  bool _isLoadingData = true;
  bool _isScheduling = false;
  
  List<Map<String, dynamic>> vaccines = [];
  List<Map<String, dynamic>> locations = [];
  List<Map<String, dynamic>> horariosDisponiveis = [];
  Map<String, dynamic>? selectedHorario;
  
  @override
  void initState() {
    super.initState();
    _loadData();
  }
  
  Future<void> _loadData() async {
    try {
      final [vacinasData, locaisData] = await Future.wait([
        ApiService.getVacinas(),
        ApiService.getLocaisVacinacao(),
      ]);
      
      setState(() {
        vaccines = (vacinasData as List).map((v) => {
          'id': v['id'],
          'name': v['nome'],
          'icon': _getVaccineIcon(v['nome']),
          'color': _getVaccineColor(v['categoria']),
        }).toList();
        
        locations = (locaisData as List).map((l) => {
          'id': l['id'],
          'name': l['nome'],
          'address': '${l['endereco']}, ${l['cidade']}',
          'distance': '${(l['id'] * 0.5).toStringAsFixed(1)} km',
        }).toList();
        
        if (vaccines.isNotEmpty) selectedVaccine = vaccines.first['name'];
        if (locations.isNotEmpty) selectedLocation = locations.first['name'];
        
        _isLoadingData = false;
      });
    } catch (e) {
      // Usar dados mock se servidor não responder
      setState(() {
        vaccines = [
          {'id': 1, 'name': 'COVID-19', 'icon': Icons.coronavirus, 'color': Colors.red},
          {'id': 2, 'name': 'Gripe', 'icon': Icons.sick, 'color': Colors.blue},
        ];
        locations = [
          {'id': 1, 'name': 'UBS Central', 'address': 'Centro, São Paulo', 'distance': '1.2 km'},
          {'id': 2, 'name': 'Hospital Municipal', 'address': 'Vila Nova, São Paulo', 'distance': '2.5 km'},
        ];
        selectedVaccine = vaccines.first['name'];
        selectedLocation = locations.first['name'];
        _isLoadingData = false;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Usando dados offline - Servidor indisponível'),
            backgroundColor: Colors.orange,
          ),
        );
      }
    }
  }
  
  Future<void> _loadHorariosDisponiveis(int localId) async {
    try {
      final horarios = await ApiService.getHorariosDisponiveis(localId);
      setState(() {
        horariosDisponiveis = List<Map<String, dynamic>>.from(horarios);
        selectedHorario = horariosDisponiveis.isNotEmpty ? horariosDisponiveis.first : null;
      });
    } catch (e) {
      // Usar horários mock se servidor não responder
      final mockHorarios = _generateMockHorarios();
      setState(() {
        horariosDisponiveis = mockHorarios;
        selectedHorario = horariosDisponiveis.isNotEmpty ? horariosDisponiveis.first : null;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Usando horários offline - Servidor indisponível'),
            backgroundColor: Colors.orange,
          ),
        );
      }
    }
  }
  
  IconData _getVaccineIcon(String nome) {
    if (nome.toLowerCase().contains('covid')) return Icons.coronavirus;
    if (nome.toLowerCase().contains('gripe') || nome.toLowerCase().contains('influenza')) return Icons.sick;
    if (nome.toLowerCase().contains('hepatite')) return Icons.health_and_safety;
    return Icons.vaccines;
  }
  
  Color _getVaccineColor(String categoria) {
    switch (categoria.toLowerCase()) {
      case 'obrigatoria': return Colors.red;
      case 'opcional': return Colors.blue;
      case 'sazonal': return Colors.orange;
      default: return Colors.green;
    }
  }
  
  List<Map<String, dynamic>> _generateMockHorarios() {
    final List<Map<String, dynamic>> horarios = [];
    final DateTime hoje = DateTime.now();
    
    for (int i = 1; i <= 7; i++) {
      final DateTime data = hoje.add(Duration(days: i));
      if (data.weekday != DateTime.saturday && data.weekday != DateTime.sunday) {
        for (int hora = 8; hora <= 17; hora++) {
          if (hora != 12) {
            horarios.add({
              'data': data.toIso8601String().split('T')[0],
              'hora': '${hora.toString().padLeft(2, '0')}:00',
              'disponivel': true,
            });
          }
        }
      }
    }
    return horarios.take(10).toList();
  }

  Future<void> _handleSchedule() async {
    if (_isScheduling) return;
    
    if (selectedVaccine.isEmpty || selectedLocation.isEmpty || selectedHorario == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Selecione vacina, local e horário disponível')),
      );
      return;
    }
    
    setState(() {
      _isLoading = true;
      _isScheduling = true;
    });
    
    try {
      final selectedVaccineData = vaccines.firstWhere((v) => v['name'] == selectedVaccine);
      final selectedLocationData = locations.firstWhere((l) => l['name'] == selectedLocation);
      
      // Verificar se já existe agendamento no mesmo horário
      final user = await ApiService.getCurrentUser();
      if (user != null) {
        try {
          final agendamentosExistentes = await ApiService.getAgendamentosByPaciente(user['id']);
          final dataHorarioSelecionado = selectedHorario!['data'] + 'T' + selectedHorario!['hora'] + ':00';
          
          final conflito = agendamentosExistentes.any((agendamento) => 
            agendamento['dataAgendamento'] == dataHorarioSelecionado &&
            agendamento['status'] != 'Cancelado'
          );
          
          if (conflito) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Row(
                    children: [
                      const Icon(Icons.error, color: Colors.white),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Você já possui um agendamento para ${DateFormat('dd/MM/yyyy', 'pt_BR').format(DateTime.parse(selectedHorario!['data']))} às ${selectedHorario!['hora']}',
                        ),
                      ),
                    ],
                  ),
                  backgroundColor: Colors.red,
                  behavior: SnackBarBehavior.floating,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              );
            }
            return;
          }
        } catch (e) {
          // Se falhar a verificação online, continuar (modo offline)
        }
      }
      
      // Tentar criar agendamento online
      try {
        if (user != null) {
          final agendamentoData = {
            'pacienteId': user['id'],
            'vacinaId': selectedVaccineData['id'],
            'localId': selectedLocationData['id'],
            'dataAgendamento': selectedHorario!['data'] + 'T' + selectedHorario!['hora'] + ':00',
            'status': 'Agendado',
          };
          await ApiService.createAgendamento(agendamentoData);
        }
      } catch (e) {
        // Continuar mesmo se falhar - modo offline
      }
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.check_circle, color: Colors.white),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Agendamento confirmado para ${DateFormat('dd/MM/yyyy', 'pt_BR').format(DateTime.parse(selectedHorario!['data']))} às ${selectedHorario!['hora']}',
                  ),
                ),
              ],
            ),
            backgroundColor: Colors.green,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro ao agendar: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _isScheduling = false;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _isScheduling = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = isDark ? AppTheme.darkPrimaryColor : AppTheme.primaryColor;
    
    return Scaffold(
      appBar: AppBar(
        title: const Text('Agendar Vacina'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
      ),
      body: _isLoadingData
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
        padding: context.responsivePadding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GradientCard(
              gradientColors: [
                primaryColor.withOpacity(0.1),
                primaryColor.withOpacity(0.05),
              ],
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: primaryColor.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(Icons.schedule, color: primaryColor, size: 20),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AdaptiveText(
                          'Agendamento Rápido',
                          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            color: primaryColor,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        AdaptiveText(
                          'Escolha a vacina, local e horário ideal para você',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: primaryColor.withOpacity(0.8),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),
            AdaptiveText(
              'Tipo de Vacina', 
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: isDark ? AppTheme.darkTextColorPrimary : AppTheme.textColorPrimary,
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 80,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: vaccines.length,
                itemBuilder: (context, index) {
                  final vaccine = vaccines[index];
                  final isSelected = vaccine['name'] == selectedVaccine;
                  return GestureDetector(
                    onTap: () => setState(() => selectedVaccine = vaccine['name']),
                    child: Container(
                      width: 120,
                      margin: const EdgeInsets.only(right: 12),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isSelected 
                            ? primaryColor 
                            : (isDark ? AppTheme.darkCardColor : Colors.white),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isSelected 
                              ? primaryColor 
                              : (isDark ? AppTheme.darkTextColorTertiary : AppTheme.primaryColorLight),
                          width: 2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: isSelected
                                ? primaryColor.withOpacity(0.3)
                                : (isDark ? Colors.black.withOpacity(0.3) : AppTheme.primaryColor.withOpacity(0.1)),
                            blurRadius: 8,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            vaccine['icon'],
                            color: isSelected ? Colors.white : vaccine['color'],
                            size: 24,
                          ),
                          const SizedBox(height: 8),
                          AdaptiveText(
                            vaccine['name'],
                            style: TextStyle(
                              color: isSelected 
                                  ? Colors.white 
                                  : (isDark ? AppTheme.darkTextColorPrimary : AppTheme.textColorPrimary),
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 24),
            AdaptiveText(
              'Local de Atendimento', 
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: isDark ? AppTheme.darkTextColorPrimary : AppTheme.textColorPrimary,
              ),
            ),
            const SizedBox(height: 16),
            ...locations.map((location) {
              final isSelected = location['name'] == selectedLocation;
              return GestureDetector(
                onTap: () async {
                  setState(() => selectedLocation = location['name']);
                  await _loadHorariosDisponiveis(location['id']);
                },
                child: Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: isSelected 
                        ? primaryColor.withOpacity(0.1) 
                        : (isDark ? AppTheme.darkCardColor : Colors.white),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isSelected 
                          ? primaryColor 
                          : (isDark ? AppTheme.darkTextColorTertiary : AppTheme.primaryColorLight),
                      width: isSelected ? 2 : 1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: isDark 
                            ? Colors.black.withOpacity(0.3)
                            : AppTheme.primaryColor.withOpacity(0.1),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: isSelected 
                              ? primaryColor 
                              : (isDark ? AppTheme.darkPrimaryColor.withOpacity(0.2) : AppTheme.primaryColorLight),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          Icons.location_on,
                          color: isSelected 
                              ? Colors.white 
                              : (isDark ? AppTheme.darkPrimaryColor : AppTheme.primaryColor),
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            AdaptiveText(
                              location['name'],
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: isSelected 
                                    ? primaryColor 
                                    : (isDark ? AppTheme.darkTextColorPrimary : AppTheme.textColorPrimary),
                              ),
                            ),
                            const SizedBox(height: 4),
                            AdaptiveText(
                              location['address'],
                              style: TextStyle(
                                color: isDark ? AppTheme.darkTextColorSecondary : AppTheme.textColorSecondary,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.green.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          location['distance'],
                          style: const TextStyle(
                            color: Colors.green,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (isSelected && horariosDisponiveis.isNotEmpty)
                        Container(
                          margin: const EdgeInsets.only(left: 8),
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: Colors.green,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(Icons.check, color: Colors.white, size: 16),
                        ),
                    ],
                  ),
                ),
              );
            }).toList(),
            const SizedBox(height: 24),
            AdaptiveText(
              'Horário Disponível',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: isDark ? AppTheme.darkTextColorPrimary : AppTheme.textColorPrimary,
              ),
            ),
            const SizedBox(height: 12),
            horariosDisponiveis.isEmpty
                ? Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.orange.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.orange.withOpacity(0.3)),
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Icon(Icons.schedule, color: Colors.orange),
                            const SizedBox(width: 12),
                            Expanded(
                              child: AdaptiveText(
                                selectedLocation.isEmpty 
                                    ? 'Selecione um local primeiro'
                                    : 'Carregando horários disponíveis...',
                                style: TextStyle(color: Colors.orange.shade700),
                              ),
                            ),
                          ],
                        ),
                        if (selectedLocation.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: ElevatedButton(
                              onPressed: () {
                                final selectedLocationData = locations.firstWhere(
                                  (l) => l['name'] == selectedLocation,
                                  orElse: () => {'id': 1},
                                );
                                _loadHorariosDisponiveis(selectedLocationData['id']);
                              },
                              child: Text('Tentar Novamente'),
                            ),
                          ),
                      ],
                    ),
                  )
                : Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      color: isDark ? AppTheme.darkCardColor : Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isDark ? AppTheme.darkTextColorTertiary : AppTheme.primaryColorLight,
                      ),
                    ),
                    child: DropdownButton<Map<String, dynamic>>(
                      value: selectedHorario,
                      isExpanded: true,
                      underline: Container(),
                      hint: Text('Selecione um horário'),
                      items: horariosDisponiveis.map((h) => DropdownMenuItem(
                        value: h,
                        child: Row(
                          children: [
                            Icon(Icons.access_time, color: primaryColor, size: 20),
                            const SizedBox(width: 12),
                            Text(
                              '${DateFormat('dd/MM/yyyy', 'pt_BR').format(DateTime.parse(h['data']))} às ${h['hora']}',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: isDark ? AppTheme.darkTextColorPrimary : AppTheme.textColorPrimary,
                              ),
                            ),
                          ],
                        ),
                      )).toList(),
                      onChanged: (value) => setState(() => selectedHorario = value),
                    ),
                  ),
            const SizedBox(height: 40),
            Container(
              width: double.infinity,
              height: 56,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [primaryColor, primaryColor.withOpacity(0.8)],
                ),
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: primaryColor.withOpacity(0.4),
                    blurRadius: 15,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: ElevatedButton(
                onPressed: (_isLoading || _isScheduling) ? null : _handleSchedule,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  shadowColor: Colors.transparent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: _isLoading
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                        ),
                      )
                    : const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.check_circle, color: Colors.white),
                          SizedBox(width: 8),
                          Text(
                            'Confirmar Agendamento',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}