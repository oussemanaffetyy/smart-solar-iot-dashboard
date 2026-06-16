import '../models/robot_model.dart';

class RobotApiService {
  Future<RobotModel> fetchRobotStatus() async {
    // Simulate a network delay
    await Future.delayed(const Duration(seconds: 1));

    // Placeholder mock data
    return RobotModel(
      status: 'idle',
      batteryLevel: 85,
      currentAction: 'En attente',
    );
  }

  Future<bool> sendCommand(String command) async {
    // Simulate network delay
    await Future.delayed(const Duration(seconds: 1));
    // Simulate successful command execution
    return true;
  }
}
