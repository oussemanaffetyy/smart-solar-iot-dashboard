class RobotModel {
  final String status; // e.g., 'idle', 'cleaning', 'charging', 'error'
  final int batteryLevel; // 0 to 100
  final String currentAction;

  RobotModel({
    required this.status,
    required this.batteryLevel,
    required this.currentAction,
  });

  factory RobotModel.fromJson(Map<String, dynamic> json) {
    return RobotModel(
      status: json['status'] as String,
      batteryLevel: json['battery_level'] as int,
      currentAction: json['current_action'] as String,
    );
  }
}
