import express from 'express';
import { checkRole, verifyToken } from '../middlewares/authMiddleware.js';
import roleMiddleware from '../middlewares/roleMiddlware.js';
import {
    getAllUsers,
    getUserById,
    updateUser,
    deleteUser,
    completeProfile,
    getCurrentUser
} from '../controllers/user.controller.js';

const router = express.Router();

// GET current logged-in user info
router.get('/me', verifyToken, getCurrentUser);

// GET All users /api/users
router.get('/', verifyToken, checkRole('admin'), getAllUsers);

// GET /api/users/:id
router.get('/:id', verifyToken, roleMiddleware, getUserById);

// PUT /api/users/:id
router.put('/:id', verifyToken, roleMiddleware, updateUser);

// DELETE /api/users/:id
router.delete('/:id', verifyToken, roleMiddleware, deleteUser);

// PUT to mark profile complete
// router.put('/complete-profile', verifyToken, completeProfile);

export default router;
